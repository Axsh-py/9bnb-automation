<?php

namespace App\Domain\LocalContentResearch;

use App\Domain\ContentGeneration\DailyPropertyArticles;
use App\Domain\ResearchEvidence\EvidenceVerificationUnavailable;
use App\Domain\ResearchEvidence\FetchResearchSource;
use App\Domain\ResearchEvidence\ResearchSourceContent;
use App\Infrastructure\Anthropic\AnthropicTimelyResearchProvider;
use App\Jobs\ProcessTimelyResearch;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;
use Throwable;

final class DailyTimelyResearch
{
    public const NEWS_PAGES_PER_LISTING = 3;

    public const MAX_PAGE_TASKS = 12;

    /**
     * Order observed article links newest first: by a /YYYY/MM/DD/ path date, otherwise by the largest article number.
     * Links without either keep their page order.
     *
     * @param  list<string>  $urls
     * @return list<string>
     */
    public static function newestFirst(array $urls): array
    {
        $key = function (string $url): int {
            if (preg_match('~/(20[0-9]{2})/([01][0-9])/([0-3][0-9])/~', $url, $date)) {
                return (int) ($date[1].$date[2].$date[3]) * 1000000;
            }
            // Article numbers: a wholly numeric path segment or query value, never digits inside a headline slug.
            parse_str((string) parse_url($url, PHP_URL_QUERY), $query);
            $numbers = array_filter([...explode('/', (string) parse_url($url, PHP_URL_PATH)), ...array_values(array_filter($query, 'is_string'))],
                fn ($part) => preg_match('/^[0-9]{3,9}$/D', $part) === 1);

            return $numbers === [] ? 0 : (int) max($numbers);
        };
        $order = array_flip($urls);
        usort($urls, fn (string $a, string $b) => $key($b) <=> $key($a) ?: $order[$a] <=> $order[$b]);

        return $urls;
    }

    public function __construct(private TimelySourceRegistry $registry, private TimelyResearchProvider $provider, private FetchResearchSource $fetcher) {}

    public function enabled(): bool
    {
        return (bool) config('timely_research.enabled') && ! config('destination_research.maintenance') && Schema::hasColumn('destination_timely_runs', 'revision');
    }

    public function dispatch(CarbonImmutable $now): int
    {
        if (! $this->enabled()) {
            return 0;
        }
        $this->reserve($now);
        DB::table('destination_timely_tasks')->whereIn('status', ['pending', 'running'])
            ->whereIn('run_id', DB::table('destination_timely_runs')->select('id')
                ->whereRaw('(`scheduled_date` < app_date((app_local_time(app_timestamp(?), (app_json_scalar_text(app_json_get(`scope`, \'timezone\')))))))', [$now->toIso8601String()]))
            ->where(fn ($q) => $q->whereNull('lease_expires_at')->orWhere('lease_expires_at', '<=', $now))
            ->update(['status' => 'failed', 'ownership_token' => null, 'lease_expires_at' => null,
                'reason' => 'scheduled_day_expired', 'finished_at' => $now]);
        $ids = DB::table('destination_timely_tasks')->whereIn('status', ['pending', 'running'])
            ->whereIn('run_id', DB::table('destination_timely_runs')->select('id')
                ->whereRaw('(`scheduled_date` <= app_date((app_local_time(app_timestamp(?), (app_json_scalar_text(app_json_get(`scope`, \'timezone\')))))))', [$now->toIso8601String()]))
            ->where(fn ($q) => $q->whereNull('retry_at')->orWhere('retry_at', '<=', $now))
            ->where(fn ($q) => $q->whereNull('lease_expires_at')->orWhere('lease_expires_at', '<=', $now))
            ->orderBy('id')->limit(max(1, min(8, (int) config('timely_research.dispatch_limit'))))->pluck('id');
        $count = 0;
        foreach ($ids as $id) {
            $token = $this->claim((int) $id, $now);
            if ($token === null) {
                continue;
            }
            try {
                ProcessTimelyResearch::dispatch((int) $id, $token)->onQueue('research-evidence');
                $count++;
            } catch (Throwable) {
                DB::table('destination_timely_tasks')->where('id', $id)->where('ownership_token', $token)
                    ->update(['status' => 'pending', 'ownership_token' => null, 'lease_expires_at' => null, 'retry_at' => $now->addMinutes(15), 'reason' => 'queue_unavailable']);
            }
        }

        return $count;
    }

    private function reserve(CarbonImmutable $now): void
    {
        $properties = app(DailyPropertyArticles::class)->properties()->get(['p.destination_id']);
        $destinations = DB::table('destinations')->whereIn('id', $properties->pluck('destination_id')->unique())
            ->when(config('timely_research.destination_ids'), fn ($query, $ids) => $query->whereIn('id', $ids))->orderBy('id')->get();
        foreach ($destinations as $destination) {
            $scope = $this->registry->forDestination($destination);
            if ($scope === null || $now->setTimezone($scope['timezone'])->hour < config('timely_research.daily_hour')) {
                continue;
            }
            DB::transaction(function () use ($destination, $scope, $now): void {
                DB::select('SELECT app_transaction_lock(\'9bnb-timely-research-daily-budget\') AS `value`');
                $date = $now->setTimezone($scope['timezone'])->toDateString();
                // Preserve work scheduled ahead under the former calendar; never backfill another paid day.
                if (DB::table('destination_timely_runs')->where('destination_id', $destination->id)->where('scheduled_date', '>', $date)->exists()) {
                    return;
                }
                $versions = DB::table('destination_timely_runs')->where('scheduled_date', $date)->where('destination_id', $destination->id)->get();
                if ($versions->contains(fn ($run) => json_decode($run->scope, true, 32, JSON_THROW_ON_ERROR) == $scope) || $versions->count() >= 2
                    || ($versions->isEmpty() && DB::table('destination_timely_runs')->where('scheduled_date', $date)->distinct()->count('destination_id') >= max(1, min(25, (int) config('timely_research.destination_limit'))))) {
                    return;
                }
                $run = DB::table('destination_timely_runs')->insertGetId(['destination_id' => $destination->id, 'scheduled_date' => $date,
                    'scope' => json_encode($scope, JSON_THROW_ON_ERROR), 'revision' => $versions->count() + 1, 'created_at' => $now]);
                $this->task($run, '', $now);
                // Revisit exact observed pages before spending the remaining budget discovering new pages.
                $prior = DB::table('destination_timely_checks as c')->where('destination_id', $destination->id)
                    ->where('checked_at', '>=', $now->subHours(36))->where('status', 'verified')
                    ->whereRaw('EXISTS (SELECT 1 AS `value` FROM JSON_TABLE(`c`.`items`, \'$[*]\' COLUMNS (`value` JSON PATH \'$\' NULL ON EMPTY ERROR ON ERROR)) AS `item` WHERE ((app_json_scalar_text(app_json_get(`item`.`value`, \'status\')) = \'scheduled\') AND (CASE WHEN (app_json_scalar_text(app_json_get(`item`.`value`, \'kind\')) = \'event\') THEN (app_date((app_json_scalar_text(app_json_get(`item`.`value`, \'ends_on\')))) >= app_date((app_local_time(app_timestamp(?), (app_json_scalar_text(app_json_get(`item`.`value`, \'timezone\'))))))) ELSE (app_date((app_json_scalar_text(app_json_get(`item`.`value`, \'published_on\')))) >= (app_date((app_local_time(app_timestamp(?), (app_json_scalar_text(app_json_get(`item`.`value`, \'timezone\')))))) - INTERVAL (7) DAY)) END)))', [$now->toIso8601String(), $now->toIso8601String()])
                    ->select('source_url')->groupBy('source_url')->orderByRaw('max(checked_at) DESC')->limit(3)->pluck('source_url')
                    ->filter(fn ($url) => $this->registry->primaryPage($url, $scope))->all();
                $urls = array_values(array_unique([...array_slice($scope['seeds'], 0, 1), ...$prior, ...$scope['seeds']]));
                foreach (array_slice($urls, 0, min(3, $this->sourceLimit())) as $url) {
                    if ($this->registry->authority($url, $scope) !== null) {
                        $this->task($run, $url, $now);
                    }
                }
                // Local news is researched separately from events: each reviewed official news listing is its own page task.
                foreach (array_slice($scope['news_seeds'] ?? [], 0, 2) as $url) {
                    if ($this->registry->authority($url, $scope) !== null) {
                        $this->task($run, $url, $now);
                    }
                }
            }, 3);
        }
    }

    private function sourceLimit(): int
    {
        return max(1, min(8, (int) config('timely_research.source_limit')));
    }

    private function task(int $runId, string $url, CarbonImmutable $now): void
    {
        DB::table('destination_timely_tasks')->insertOrIgnore(['run_id' => $runId, 'kind' => $url === '' ? 'discovery' : 'page',
            'url' => $url, 'status' => 'pending', 'created_at' => $now]);
    }

    public function claim(int $id, CarbonImmutable $now): ?string
    {
        if (! $this->enabled()) {
            return null;
        }

        return DB::transaction(function () use ($id, $now): ?string {
            $task = DB::table('destination_timely_tasks')->where('id', $id)->lockForUpdate()->first();
            if ($task === null || ! in_array($task->status, ['pending', 'running'], true)
                || ($task->lease_expires_at && CarbonImmutable::parse($task->lease_expires_at)->isAfter($now))
                || ($task->retry_at && CarbonImmutable::parse($task->retry_at)->isAfter($now))) {
                return null;
            }
            $run = DB::table('destination_timely_runs')->where('id', $task->run_id)->sole();
            $destination = DB::table('destinations')->where('id', $run->destination_id)->first();
            $scope = json_decode($run->scope, true, 32, JSON_THROW_ON_ERROR);
            if ($run->scheduled_date > $now->setTimezone($scope['timezone'])->toDateString()) {
                return null;
            }
            if ($task->attempts >= 2 || $run->scheduled_date !== $now->setTimezone($scope['timezone'])->toDateString()
                || $destination === null || $this->registry->forDestination($destination) != json_decode($run->scope, true, 32, JSON_THROW_ON_ERROR)) {
                DB::table('destination_timely_tasks')->where('id', $id)->update(['status' => 'failed', 'reason' => 'attempt_budget_or_day_expired',
                    'ownership_token' => null, 'lease_expires_at' => null, 'finished_at' => $now]);

                return null;
            }
            $token = (string) Str::uuid();
            DB::table('destination_timely_tasks')->where('id', $id)->update(['status' => 'running', 'attempts' => $task->attempts + 1,
                'ownership_token' => $token, 'lease_expires_at' => $now->addMinutes(6), 'execution_started_at' => null,
                'retry_at' => null, 'finished_at' => null, 'reason' => null]);

            return $token;
        }, 3);
    }

    private function owned(int $id, string $token, bool $lock = false): ?object
    {
        if (! $this->enabled()) {
            return null;
        }
        $query = DB::table('destination_timely_tasks')->where('id', $id)->where('status', 'running')->where('ownership_token', $token)
            ->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))');
        $task = $lock ? $query->lockForUpdate()->first() : $query->first();
        if ($task === null) {
            return null;
        }
        $run = DB::table('destination_timely_runs')->where('id', $task->run_id)->sole();
        $destination = DB::table('destinations')->where('id', $run->destination_id)->where('status', 'active')->first();
        $scope = json_decode($run->scope, true, 32, JSON_THROW_ON_ERROR);
        if ($destination === null || $this->registry->forDestination($destination) != $scope
            || (config('timely_research.destination_ids') && ! in_array((int) $destination->id, config('timely_research.destination_ids'), true))
            || $run->scheduled_date !== CarbonImmutable::now($scope['timezone'])->toDateString()
            || ! app(DailyPropertyArticles::class)->properties()->where('p.destination_id', $destination->id)->exists()) {
            return null;
        }
        $task->scope = $scope;
        $task->destination_id = $destination->id;

        return $task;
    }

    public function execute(int $id, string $token): bool
    {
        $task = $this->owned($id, $token);
        if ($task === null) {
            return false;
        }
        // A duplicate queue delivery must not repeat a paid call under the same lease.
        if (DB::table('destination_timely_tasks')->where('id', $id)->where('ownership_token', $token)
            ->whereNull('execution_started_at')->whereRaw('(`lease_expires_at` > UTC_TIMESTAMP(6))')
            ->update(['execution_started_at' => CarbonImmutable::now()]) !== 1) {
            return false;
        }
        $source = null;
        $items = $urls = [];
        $failure = null;
        // A reviewed news listing is researched by an official-domain news search: fetched text has no links to follow.
        $newsSearch = $task->kind === 'page' && in_array($task->url, array_map(fn ($url) => (new PublicWebSourceUrl($url))->value, $task->scope['news_seeds'] ?? []), true);
        $stage = $task->kind === 'discovery' || $newsSearch ? 'discovery' : 'source_fetch';
        $retrySeconds = 1800;
        try {
            if ($task->kind === 'discovery') {
                $urls = $this->provider->discover($task->scope, CarbonImmutable::now());
            } elseif ($newsSearch) {
                $urls = array_values(array_filter($this->provider->discover($task->scope, CarbonImmutable::now(), (string) parse_url($task->url, PHP_URL_HOST)),
                    fn ($url) => is_string($url) && $this->registry->primaryPage($url, $task->scope)));
            } else {
                if ($this->registry->authority($task->url, $task->scope) === null) {
                    throw new \RuntimeException;
                }
                $source = $this->fetcher->handle(new PublicWebSourceUrl($task->url));
                if ($source->fetchStatus === 'unsupported') {
                    throw new EvidenceVerificationUnavailable('source_unsupported');
                }
                if ($source->url->value !== $task->url || $source->fetchStatus !== 'fetched' || ! $source->text) {
                    throw new \RuntimeException;
                }
                // A provider-cached copy must still be fresh when the lease ends; never pay to extract a stale page.
                if ($source->fetchedAt !== null && ($source->fetchedAt->isFuture()
                    || $source->fetchedAt->lessThan(CarbonImmutable::parse($task->lease_expires_at)->subHours(36)))) {
                    throw new EvidenceVerificationUnavailable('source_stale');
                }
                $stage = 'source_verification';
                if ($this->registry->primaryPage($task->url, $task->scope)) {
                    $items = $this->provider->extract($source, $task->scope, CarbonImmutable::now());
                } else {
                    $urls = $this->registry->linkedPages($source->text, $task->url, $task->scope);
                }
            }
        } catch (Throwable $error) {
            $failure = $stage.'_unavailable';
            if ($error instanceof EvidenceVerificationUnavailable) {
                $retrySeconds = max(1800, min(86400, $error->retryAfter));
                if (in_array($error->reason, ['source_unsupported', 'source_stale', 'source_fetch_unavailable', 'provider_rate_limited', 'provider_timeout',
                    'provider_request_unavailable', 'provider_configuration', 'provider_upstream_unavailable'], true)) {
                    $failure = $error->reason;
                }
            } elseif ($error instanceof \InvalidArgumentException && $stage === 'source_verification') {
                $failure = 'source_contract_rejected';
                if (preg_match('/^[a-z_]{3,64}$/D', $error->getMessage())) {
                    Log::notice('Timely source contract rejected', ['task_id' => $id, 'reason' => $error->getMessage()]);
                }
            } elseif (in_array($error->getMessage(), ['incomplete_discovery', 'discovery_provenance_invalid',
                'discovery_provenance_missing', 'discovery_unavailable', 'verification_unavailable'], true)
                || preg_match('/^timely_provider_http_[345][0-9]{2}$/D', $error->getMessage())) {
                $failure = $error->getMessage();
            }
        }

        return DB::transaction(function () use ($id, $token, $source, $items, $urls, $failure, $retrySeconds, $newsSearch): bool {
            $task = $this->owned($id, $token, true);
            if ($task === null) {
                return false;
            }
            $now = CarbonImmutable::now();
            if ($task->kind === 'page' && ! $newsSearch) {
                $this->persistPage($task, $source, $items, $failure, $now);
            }
            if ($failure === null && $urls !== []) {
                DB::table('destination_timely_runs')->where('id', $task->run_id)->lockForUpdate()->sole();
                $this->rememberCandidates($task, $urls, $now);
                $pages = DB::table('destination_timely_tasks')->where('run_id', $task->run_id)->where('kind', 'page');
                $newsSeeds = array_map(fn ($url) => (new PublicWebSourceUrl($url))->value, $task->scope['news_seeds'] ?? []);
                // News listings never take the place of event pages.
                $limit = $this->sourceLimit() + (clone $pages)->whereIn('url', $newsSeeds)->count();
                if ($task->kind === 'discovery') {
                    $indexes = DB::table('destination_timely_tasks')->where('run_id', $task->run_id)->where('kind', 'page')
                        ->whereIn('status', ['pending', 'running'])->pluck('url')->filter(fn ($url) => ! $this->registry->primaryPage($url, $task->scope))->count();
                    $limit -= min(2, $indexes);
                }
                if ($task->kind === 'page' && in_array($task->url, $newsSeeds, true)) {
                    // A news listing adds its three newest linked articles, within a hard cap for the run.
                    $urls = self::newestFirst($urls);
                    $limit = min(self::MAX_PAGE_TASKS, (clone $pages)->count() + self::NEWS_PAGES_PER_LISTING);
                }
                foreach ($urls as $url) {
                    if (DB::table('destination_timely_tasks')->where('run_id', $task->run_id)->where('kind', 'page')->count() >= $limit) {
                        break;
                    }
                    if (is_string($url) && $this->registry->primaryPage($url, $task->scope)) {
                        $this->task($task->run_id, (new PublicWebSourceUrl($url))->value, $now);
                    }
                }
            }
            $terminal = $task->attempts >= 2 || $failure === 'source_unsupported';
            DB::table('destination_timely_tasks')->where('id', $id)->update([
                'status' => $failure === null ? 'completed' : ($terminal ? 'failed' : 'pending'),
                'reason' => $failure, 'ownership_token' => null, 'lease_expires_at' => null,
                'retry_at' => $failure !== null && ! $terminal ? $now->addSeconds($retrySeconds) : null, 'finished_at' => $now,
            ]);
            $this->scheduleFallbacks($task, $now);

            return $failure === null;
        }, 3);
    }

    /** Retain only URLs observed by the owned provider discovery or a fetched official index. */
    private function rememberCandidates(object $task, array $urls, CarbonImmutable $now): void
    {
        if (! Schema::hasTable('destination_timely_candidates')) {
            return;
        }
        foreach ($urls as $url) {
            $candidates = DB::table('destination_timely_candidates')->where('run_id', $task->run_id);
            if ((clone $candidates)->count() >= 20) {
                break;
            }
            if (! is_string($url) || ! $this->registry->primaryPage($url, $task->scope) || (clone $candidates)->where('url', $url)->exists()) {
                continue;
            }
            DB::table('destination_timely_candidates')->insert(['run_id' => $task->run_id, 'observed_task_id' => $task->id,
                'ownership_token' => $task->ownership_token, 'url' => (new PublicWebSourceUrl($url))->value, 'observed_at' => $now]);
        }
    }

    /** At most two replacement pages, eight pages total; never reset a terminal task or paid attempt. */
    private function scheduleFallbacks(object $task, CarbonImmutable $now): void
    {
        if (! Schema::hasTable('destination_timely_candidates')) {
            return;
        }
        DB::table('destination_timely_runs')->where('id', $task->run_id)->lockForUpdate()->sole();
        $pages = DB::table('destination_timely_tasks')->where('run_id', $task->run_id)->where('kind', 'page');
        $failures = (clone $pages)->where('status', 'failed')->whereIn('reason', ['source_unsupported', 'source_fetch_unavailable', 'source_contract_rejected'])->count();
        if ($failures === 0) {
            return;
        }
        $limit = min(8, $this->sourceLimit() + min(2, $failures));
        $candidates = DB::table('destination_timely_candidates')->where('run_id', $task->run_id)->orderBy('id')->pluck('url');
        foreach ($candidates as $url) {
            if ((clone $pages)->count() >= $limit) {
                break;
            }
            if ($this->registry->primaryPage($url, $task->scope)) {
                $this->task($task->run_id, $url, $now);
            }
        }
    }

    private function persistPage(object $task, ?ResearchSourceContent $source, array $items, ?string $failure, CarbonImmutable $now): void
    {
        $check = DB::table('destination_timely_checks')->insertGetId([
            'task_id' => $task->id, 'destination_id' => $task->destination_id, 'ownership_token' => $task->ownership_token,
            'source_url' => $task->url, 'source_title' => $source?->title, 'source_authority' => $this->registry->authority($task->url, $task->scope),
            'status' => $failure === null ? 'verified' : 'unavailable', 'page_text' => $source?->text, 'page_hash' => '',
            'fetched_at' => $source?->fetchedAt, 'checked_at' => $now, 'items' => json_encode($failure === null ? $items : [], JSON_THROW_ON_ERROR),
            'policy_hash' => AnthropicTimelyResearchProvider::policyHash(), 'model_name' => config('destination_research.anthropic.model'),
        ]);
        if ($failure !== null) {
            return;
        }
        foreach ($items as $index => $item) {
            DB::table('destination_local_evidence')->insert([
                'timely_check_id' => $check, 'timely_item_index' => $index, 'destination_id' => $task->destination_id,
                'name' => $item['name'], 'identity_key' => 'timely:'.$item['identity'], 'category' => $item['kind'] === 'event' ? 'activity' : 'destination',
                'description' => $item['description'], 'address' => $item['venue'], 'operating_status' => $item['kind'] === 'event' ? 'listed' : 'not_applicable',
                'source_url' => $task->url, 'source_authority' => $this->registry->authority($task->url, $task->scope), 'checked_at' => $source->fetchedAt,
                'geography_excerpt' => $item['geography_excerpt'], 'excerpts' => json_encode($item['excerpts'], JSON_THROW_ON_ERROR), 'evidence_hash' => '',
            ]);
        }
    }
}
