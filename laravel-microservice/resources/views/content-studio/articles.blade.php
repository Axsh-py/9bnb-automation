<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <meta name="robots" content="noindex,nofollow">
    <title>Automatic articles · 9bnb Content Studio</title>
    <link rel="stylesheet" href="{{ asset('content-studio/automation.css') }}">
</head>
<body>
    <header class="topbar"><a class="brand" href="{{ route('studio.dashboard') }}">9bnb<span>CONTENT STUDIO</span></a><a href="{{ route('studio.dashboard') }}">Property dashboard</a></header>
    <main>
        <div class="page-heading"><div><p class="eyebrow">ARTICLE HISTORY</p><h1>Automatic articles</h1><p class="muted">Distinct topics for each property, with the actual date and result of every daily check.</p></div></div>
        <p class="notice">Daily article automation is {{ $enabled ? 'on' : 'off' }}. Up to one new article per property per day when there is enough fresh, unused evidence. Articles remain unpublished.</p>
        <p><a href="{{ route('studio.events') }}">See verified events, local news and source checks →</a></p>
        <p class="muted">Research keeps its existing 3-day schedule and 7-day fallback search window. Generation and retry times use each property's local timezone. Historical scheduled dates retain the calendar shown in their row. Previous property-guide rewrites remain in the property dashboard.</p>
        <section class="panel">
            <form method="get" action="{{ route('studio.articles') }}" class="panel-heading">
                <label>Property <select name="property"><option value="">All properties</option>@foreach($properties as $property)<option value="{{ $property->public_id }}" @selected(($filters['property'] ?? '') === $property->public_id)>{{ $property->title }}</option>@endforeach</select></label>
                <label>From <input type="date" name="from" value="{{ $from }}" required></label>
                <label>To <input type="date" name="to" value="{{ $to }}" required></label>
                <button type="submit" class="secondary">Show results</button>
            </form>
            <div class="table-scroll"><table>
                <caption class="sr-only">Daily property article results</caption>
                <thead><tr><th>Scheduled date</th><th>Property</th><th>Topic / article</th><th>Result</th><th>Generated</th><th>Content</th></tr></thead>
                <tbody>
                @forelse($records as $record)
                    @php
                        $status = $record->draft_id ? 'Ready for review' : match($record->generation_status) {
                            'exhausted' => 'Needs attention', 'stale' => 'Source changed', 'running' => 'Writing and checking facts',
                            'retry_wait' => 'Retry scheduled', 'pending' => 'Queued', default => match($record->status) {
                                'waiting_topic' => 'Waiting for a different topic', 'waiting_evidence' => 'Waiting for evidence',
                                'waiting_generation' => 'Waiting', default => 'Queued',
                            },
                        };
                        $reason = match($record->reason_code ?? $record->reason) {
                            'insufficient_topic_detail', 'not_enough_unused_evidence' => 'Not enough distinct detail for a useful new article.',
                            'fresh_verified_evidence_unavailable' => 'Waiting for fresh verified research.',
                            'topics_already_covered' => 'Available topics are already in this property’s article history.',
                            'previous_article_processing' => 'The previous article is still processing.',
                            'daily_budget_reached' => 'The daily generation limit has been reached.',
                            'thin_content' => 'The writing did not meet the required article length.',
                            'grounding_failed' => 'The factual checks did not pass.',
                            'generator_invalid_response' => 'The article did not pass the writing checks.',
                            'source_changed' => 'The property or selected evidence changed before completion.',
                            'policy_unavailable', 'policy_changed', 'feature_disabled' => 'Automation configuration needs attention.',
                            'draft_created', 'topic_selected' => '',
                            default => 'The latest automated attempt has not completed successfully.',
                        };
                    @endphp
                    <tr>
                        <td>{{ $record->scheduled_date }}<br><span class="muted">{{ $record->scheduled_timezone }}</span></td>
                        <td><strong>{{ $record->property_name }}</strong><br>{{ $record->city }}<br>{{ $record->timezone }}</td>
                        <td>{{ $record->title ?? $record->topic_title ?? 'No topic selected yet' }}</td>
                        <td><strong>{{ $status }}</strong>@if($reason)<br>{{ $reason }}@endif
                            @if($record->retry_at)<br>Retry: {{ \Carbon\CarbonImmutable::parse($record->retry_at)->setTimezone($record->timezone)->format('d M, H:i') }}@endif
                            @if(!$record->draft_id && $record->failure_count)
                                <br>Failed attempts: {{ $record->failure_count }} / 3
                            @endif
                        </td>
                        <td>{{ $record->generated_at ? \Carbon\CarbonImmutable::parse($record->generated_at)->setTimezone($record->timezone)->format('d M Y, H:i') : '—' }}</td>
                        <td>@if($record->draft_id)<a href="{{ route('studio.article', ['draft' => $record->draft_id]) }}">Read full article</a><br>{{ $record->word_count }} words · Unpublished @else No article saved @endif</td>
                    </tr>
                @empty
                    <tr><td colspan="6">No daily article checks recorded for this period. Existing drafts are available from the property dashboard.</td></tr>
                @endforelse
                </tbody>
            </table></div>
            <div class="pagination">@if($records->previousPageUrl())<a href="{{ $records->previousPageUrl() }}">Previous</a>@endif <span>Page {{ $records->currentPage() }} of {{ $records->lastPage() }}</span> @if($records->nextPageUrl())<a href="{{ $records->nextPageUrl() }}">Next</a>@endif</div>
        </section>
    </main>
</body>
</html>
