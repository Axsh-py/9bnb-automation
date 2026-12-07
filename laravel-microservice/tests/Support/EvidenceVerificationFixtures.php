<?php

namespace Tests\Support;

use App\Domain\DestinationIntelligence\BeginDestinationResearchExecution;
use App\Domain\DestinationIntelligence\BeginDestinationResearchFallback;
use App\Domain\DestinationIntelligence\ClaimDestinationResearchCycle;
use App\Domain\LocalContentResearch\DestinationResearchCandidate;
use App\Domain\LocalContentResearch\DestinationResearchCandidateSet;
use App\Domain\LocalContentResearch\DestinationResearchRequest;
use App\Domain\LocalContentResearch\DestinationResearchResult;
use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use App\Domain\LocalContentResearch\RecordDestinationResearchDiscovery;
use App\Models\Destination;
use App\Models\DestinationResearchDiscovery;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use Illuminate\Support\Str;

trait EvidenceVerificationFixtures
{
    protected function discovery(int $count = 1, array $stateFields = [], ?string $extract = null, array $urls = [], bool $fallback = false): DestinationResearchDiscovery
    {
        $destination = Destination::create(['canonical_key' => 'mx/'.Str::uuid(), 'name' => 'Puebla', 'slug' => 'puebla',
            'city' => 'Puebla', 'region' => 'Puebla', 'country' => 'Mexico', 'country_code' => 'MX',
            'location_type' => 'city', 'status' => 'active']);
        $state = DestinationResearchState::create(['destination_id' => $destination->id] + $stateFields)->fresh();
        $run = app(ClaimDestinationResearchCycle::class)->handle($state->id, $this->researchNow);
        app(BeginDestinationResearchExecution::class)->handle($run->run_token, $this->researchNow);
        if ($fallback) {
            $run = app(BeginDestinationResearchFallback::class)->handle(
                $run->run_token, new DestinationResearchResult(0, false, 'verified-primary-fixture'), $this->researchNow);
        }
        $candidates = [];
        for ($index = 0; $index < $count; $index++) {
            $candidates[] = new DestinationResearchCandidate(new PublicWebSourceUrl($urls[$index] ?? 'https://puebla.gob.mx/news/'.$index),
                'anthropic', 'srvtoolu_fixture'.$index.':0', $extract === null ? 'web_search' : 'web_fetch',
                'Destination update', null, null, null, null, $this->researchNow,
                $extract === null ? null : $this->researchNow, $extract,
                $extract === null ? null : 'extracted_text', 'Puebla, Puebla, MX');
        }
        app(RecordDestinationResearchDiscovery::class)->handle(
            new DestinationResearchRequest($destination, $run->run_token, $run->research_mode, $run->research_scope,
                $fallback ? 'fallback' : 'primary', $fallback ? $run->fallback_window_started_at : $run->window_started_at,
                $fallback ? $run->fallback_window_ended_at : $run->window_ended_at),
            new DestinationResearchCandidateSet('anthropic', $this->researchNow, $candidates, 'msg_fixture', 'claude-sonnet-5', false, 0, 10, 10));

        return DestinationResearchDiscovery::where('research_run_id', $run->id)->sole();
    }

    protected function fetchedResponse(string $url = 'https://puebla.gob.mx/news/0', ?string $text = null): array
    {
        return ['type' => 'message', 'role' => 'assistant', 'stop_reason' => 'end_turn',
            'content' => [
                ['type' => 'server_tool_use', 'id' => 'srvtoolu_fetch1', 'name' => 'web_fetch', 'input' => ['url' => $url]],
                ['type' => 'web_fetch_tool_result', 'tool_use_id' => 'srvtoolu_fetch1', 'content' => [
                    'type' => 'web_fetch_result', 'url' => $url, 'retrieved_at' => CarbonImmutable::now()->toIso8601String(),
                    'content' => ['type' => 'document', 'title' => 'Official destination update',
                        'source' => ['type' => 'text', 'media_type' => 'text/plain',
                            'data' => $text ?? $this->sourceText()]],
                ]],
                ['type' => 'text', 'text' => 'Untrusted model prose is deliberately ignored.'],
            ]];
    }

    protected function sourceText(): string
    {
        $date = $this->sourceDate();

        return "Location: Puebla, Puebla, Mexico\nPublished: {$date}\nPuebla museum opened on {$date}.\nVisitor information is available at the museum.";
    }

    protected function sourceDate(): string
    {
        // A complete UTC day strictly inside the rolling three-day window.
        return ($this->researchNow ?? CarbonImmutable::now('UTC'))->subDay()->toDateString();
    }
}
