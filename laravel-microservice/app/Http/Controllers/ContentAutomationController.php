<?php

namespace App\Http\Controllers;

use App\Domain\ContentAutomation\PropertyContentStatus;
use App\Domain\ContentAutomation\PropertyDailyActivity;
use App\Domain\ContentAutomation\ReviewDailyArticle;
use App\Domain\ContentAutomation\ReviewPropertyDraft;
use App\Domain\ContentAutomation\SystemHealthCheck;
use App\Domain\ContentGeneration\DailyPropertyArticles;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\URL;
use InvalidArgumentException;

final class ContentAutomationController extends Controller
{
    public function index(Request $request, PropertyContentStatus $status)
    {
        $valid = $request->validate(['page' => 'sometimes|integer|min:1|max:100000', 'per_page' => 'sometimes|integer|min:1|max:100']);

        return response()->json($status->listing((int) ($valid['page'] ?? 1), (int) ($valid['per_page'] ?? 25)));
    }

    public function detail(Request $request, PropertyContentStatus $status)
    {
        $valid = $request->validate(['version' => 'sometimes|integer|min:1']);

        $detail = $status->detail($request->route('property'), isset($valid['version']) ? (int) $valid['version'] : null);
        $grant = $request->attributes->get('studio_grant');
        if ($detail['draft'] !== null && $grant !== null) {
            $detail['website_preview_url'] = $request->attributes->get('studio_session', false)
                ? route('studio.article', ['draft' => $detail['draft']['id']], absolute: false)
                : URL::temporarySignedRoute('content-studio.article', CarbonImmutable::parse($grant->expires_at), ['draft' => $detail['draft']['id'], 'grant' => $grant->id], absolute: false);
        }
        foreach ($detail['daily']['days'] as &$day) {
            foreach ($day['articles'] as &$article) {
                $article['preview_url'] = $this->preview($request, $grant, $article['id']);
            }
        }
        unset($day, $article);

        return response()->json(['data' => $detail]);
    }

    public function dashboard(Request $request)
    {
        $grant = $request->attributes->get('studio_grant');
        $expires = CarbonImmutable::parse($grant->expires_at);
        $sessionAccess = (bool) $request->attributes->get('studio_session', false);
        $links = ['index' => $sessionAccess ? route('studio.data', absolute: false) : URL::temporarySignedRoute('automation.data', $expires, ['grant' => $grant->id], absolute: false),
            'review' => $sessionAccess ? route('studio.review', absolute: false) : URL::temporarySignedRoute('automation.review', $expires, ['grant' => $grant->id], absolute: false)];

        // Data responses sign each property route; no integration token reaches the browser.
        return response()->view('content-studio.automation', compact('grant', 'links', 'sessionAccess'));
    }

    public function data(Request $request, PropertyContentStatus $status)
    {
        $response = $this->index($request, $status)->getData(true);
        $grant = $request->attributes->get('studio_grant');
        foreach ($response['data'] as &$property) {
            $property['links'] = $this->links($request, $grant, $property['property_id']);
            $property['daily_today'] = app(PropertyDailyActivity::class)->todayStatus($property['property_snapshot_id']);
        }

        return response()->json($response);
    }

    public function action(Request $request, ReviewPropertyDraft $review)
    {
        $valid = $request->validate(['draft_id' => 'required|integer|min:1', 'action' => 'required|in:reviewed,approved,changes_requested,regenerate',
            'notes' => 'nullable|string|max:2000', 'idempotency_key' => 'required|uuid']);
        // The route property must own the requested draft, including historical URL aliases.
        $property = app(PropertyContentStatus::class)->detail($request->route('property'), (int) $valid['draft_id']);
        abort_unless($property['can_review'], 409, 'A newer property version or draft is available. Refresh before reviewing.');
        try {
            $review->handle((int) $valid['draft_id'], $request->attributes->get('studio_grant')->id, $valid['action'], (string) ($valid['notes'] ?? ''), $valid['idempotency_key']);
        } catch (InvalidArgumentException $e) {
            return response()->json(['message' => $e->getMessage()], 409);
        } catch (\PDOException) {
            return response()->json(['message' => 'The review state changed or generation is already processing. Refresh and try again.'], 409);
        }

        return response()->json(['message' => $valid['action'] === 'regenerate' ? 'A new draft is queued. The current draft is preserved.' : 'Review saved. Website publishing remains off.',
            'data' => app(PropertyContentStatus::class)->detail($request->route('property'))]);
    }

    /**
     * One place for the editor's work across all properties: topics to choose today, articles to review, and why others are idle.
     * Read-only: it never schedules or retries research or writing.
     */
    public function review(Request $request, DailyPropertyArticles $articles)
    {
        $grant = $request->attributes->get('studio_grant');
        $choose = $toReview = $idle = [];
        foreach ($articles->properties()->orderBy('p.title')->get(['p.id', 'p.public_id', 'p.title', 'p.city']) as $property) {
            $daily = app(PropertyDailyActivity::class)->forSnapshot($property->id);
            if (! $daily['included']) {
                continue;
            }
            $links = $this->links($request, $grant, $property->public_id);
            $base = ['property_id' => $property->public_id, 'property_name' => $property->title, 'city' => $property->city,
                'timezone' => $daily['timezone'], 'links' => $links];
            $today = $daily['days'][0];
            if (collect($today['options'])->contains('can_choose', true)) {
                $choose[] = [...$base, 'day' => $today];
            }
            foreach ($daily['days'] as $day) {
                foreach ($day['articles'] as $article) {
                    // Only articles the editor can act on; held or historical versions stay in each property's history.
                    if ($article['can_approve']) {
                        $toReview[] = [...$base, 'date' => $day['date'], 'article' => [...$article, 'preview_url' => $this->preview($request, $grant, $article['id'])]];
                    }
                }
            }
            if (! collect($today['options'])->contains('can_choose', true) && ! collect($today['articles'])->contains('can_approve', true)) {
                $idle[] = [...$base, 'status' => $today['article_status'],
                    'reason' => $today['article_status'] === 'not_due' ? null : ($today['article_reason'] ?? $daily['today']['planner_reason']),
                    'generation' => $today['generation'], 'next_research_at' => $daily['schedule']['next_research_at'],
                    'next_article_check_at' => $daily['schedule']['next_article_check_at']];
            }
        }

        return response()->json(['observed_at' => CarbonImmutable::now('UTC')->toIso8601String(),
            'health' => app(SystemHealthCheck::class)->handle(CarbonImmutable::now()),
            'choose' => $choose, 'review' => $toReview, 'idle' => $idle]);
    }

    private function preview(Request $request, ?object $grant, int $draftId): ?string
    {
        if ($grant === null) {
            return null;
        }

        return $request->attributes->get('studio_session', false)
            ? route('studio.article', ['draft' => $draftId], absolute: false)
            : URL::temporarySignedRoute('content-studio.article', CarbonImmutable::parse($grant->expires_at), ['draft' => $draftId, 'grant' => $grant->id], absolute: false);
    }

    /** The editor picks one of today's verified topic options; only then is the article written. */
    public function choose(Request $request, PropertyContentStatus $status, DailyPropertyArticles $articles)
    {
        $valid = $request->validate(['option_id' => 'required|integer|min:1']);
        $identity = DB::table('property_snapshots')->where('public_id', $request->route('property'))->first(['source_system', 'source_property_id']);
        $option = DB::table('content_article_options as o')->join('content_article_days as d', 'd.id', '=', 'o.day_id')
            ->where('o.id', $valid['option_id'])->first(['d.source_system', 'd.source_property_id']);
        abort_if($identity === null || $option === null || $option->source_system !== $identity->source_system
            || $option->source_property_id !== $identity->source_property_id, 404);
        try {
            $articles->choose((int) $valid['option_id'], $request->attributes->get('studio_grant')->id, CarbonImmutable::now());
        } catch (InvalidArgumentException $e) {
            return response()->json(['message' => $e->getMessage()], 409);
        }

        return response()->json(['message' => 'Topic chosen. The article is now being written and fact-checked; it will appear here for your approval.',
            'data' => $this->detail($request, $status)->getData(true)['data']]);
    }

    /** Review a daily topic article; approval makes it visible on the demo website only. */
    public function dailyReview(Request $request, PropertyContentStatus $status, ReviewDailyArticle $review)
    {
        $valid = $request->validate(['draft_id' => 'required|integer|min:1', 'action' => 'required|in:approved,changes_requested',
            'notes' => 'nullable|string|max:2000', 'idempotency_key' => 'required|uuid']);
        $identity = DB::table('property_snapshots')->where('public_id', $request->route('property'))->first(['source_system', 'source_property_id']);
        abort_if($identity === null || ! DB::table('content_drafts as d')->join('content_article_topics as t', 't.request_id', '=', 'd.request_id')
            ->where('d.id', $valid['draft_id'])->where('t.source_system', $identity->source_system)
            ->where('t.source_property_id', $identity->source_property_id)->exists(), 404);
        try {
            $review->handle((int) $valid['draft_id'], $request->attributes->get('studio_grant')->id, $valid['action'], (string) ($valid['notes'] ?? ''), $valid['idempotency_key']);
        } catch (InvalidArgumentException $e) {
            return response()->json(['message' => $e->getMessage()], 409);
        } catch (\PDOException) {
            return response()->json(['message' => 'The review state changed. Refresh and try again.'], 409);
        }

        return response()->json(['message' => $valid['action'] === 'approved' ? 'Approved. The article now appears on the demo website; 9bnb.com publishing remains off.' : 'Review saved.',
            'data' => $this->detail($request, $status)->getData(true)['data']]);
    }

    private function links(Request $request, object $grant, string $property): array
    {
        if ($request->attributes->get('studio_session', false)) {
            return ['detail' => route('studio.detail', ['property' => $property], absolute: false),
                'action' => route('studio.action', ['property' => $property], absolute: false),
                'choose' => route('studio.choose', ['property' => $property], absolute: false),
                'daily_review' => route('studio.daily-review', ['property' => $property], absolute: false)];
        }
        $expires = CarbonImmutable::parse($grant->expires_at);
        $signed = fn (string $name) => URL::temporarySignedRoute($name, $expires, ['grant' => $grant->id, 'property' => $property], absolute: false);

        return ['detail' => $signed('automation.detail'), 'action' => $signed('automation.action'),
            'choose' => $signed('automation.choose'), 'daily_review' => $signed('automation.daily-review')];
    }
}
