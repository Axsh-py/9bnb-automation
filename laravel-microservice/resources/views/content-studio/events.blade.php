<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex,nofollow">
    <title>Events and local news · 9bnb Content Studio</title><link rel="stylesheet" href="{{ asset('content-studio/automation.css') }}?v={{ filemtime(public_path('content-studio/automation.css')) }}"></head>
<body class="events-page">
<header class="topbar"><a class="brand" href="{{ route('studio.dashboard') }}">9bnb<span>CONTENT STUDIO</span></a><a href="{{ route('studio.articles') }}">Automatic articles</a></header>
<main>
    <div class="page-heading"><div><p class="eyebrow">VERIFIED RESEARCH</p><h1>Events and local news</h1><p class="muted">Exact source pages, local event dates and the properties served by each city check.</p></div></div>
    <p class="notice">Daily event/news research is {{ $enabled ? 'on' : 'off' }}. Focus: ongoing events, the next 7 local days and news published in the last 7 days. Research is shared by properties in the same destination. Verified facts become a natural blog section; articles remain unpublished.</p>
    <p class="muted">Event dates and check times use each Mexican destination's local timezone. A published schedule is not a guarantee an event will take place. City and regional matches do not establish distance from a property.</p>
    @if($unconfigured->isNotEmpty())<p class="notice">Official source setup is needed for: {{ $unconfigured->join(', ') }}.</p>@endif
    <section class="panel"><form method="get" class="panel-heading"><label>Property <select name="property"><option value="">All properties</option>@foreach($properties as $property)<option value="{{ $property->public_id }}" @selected(($filters['property'] ?? '') === $property->public_id)>{{ $property->title }}</option>@endforeach</select></label><button type="submit" class="secondary">Show research</button></form></section>
    <section class="panel"><div class="panel-heading"><div><h2>Daily coverage by property</h2><p class="muted">Daily checks start at {{ sprintf('%02d:00', config('timely_research.daily_hour')) }} in each property's local timezone while the server and workers are running. A completed check can legitimately find no usable current facts. Existing destination research keeps its 3-day schedule and 7-day fallback.</p></div></div><div class="table-scroll"><table><thead><tr><th>Property / area</th><th>Last actual source check</th><th>This week</th><th>Result / next daily check</th></tr></thead><tbody>
        @foreach($coverage as $row)<tr><td><strong>{{ $row['property'] }}</strong><br>{{ $row['city'] }}<br><span class="muted">{{ $row['timezone'] }}</span><br><a href="{{ route('studio.demo.story', $row['public_id']) }}#journal-whats-on">Open property blog preview ↗</a></td><td>{{ $row['last_checked_at'] ?? 'No source check yet' }}@if($row['last_checked_at']) local time @endif</td><td>{{ $row['verified_items_this_week'] }} verified event/news items</td><td>{{ $row['status'] }}@if($row['next_source_retry'])<br>Source retry: {{ $row['next_source_retry'] }}@endif<br><span class="muted">Next daily check: {{ $row['next_daily_check'] ?? 'Not scheduled' }}</span></td></tr>@endforeach
    </tbody></table></div></section>
    @foreach([['news', 'Local news — by date found', 'Official local news published within 7 days of the day it was found. News reports what was announced; it is not an invitation to attend.'], ['event', 'Events — by date found', 'Dated events from official sources. Labels show the status today, so a past event is never presented as upcoming.']] as [$kind, $title, $note])
    @php $byDate = array_filter(array_map(fn ($items) => array_values(array_filter($items, fn ($item) => $item['kind'] === $kind)), $history)); @endphp
    <section class="panel" id="history-{{ $kind }}"><div class="panel-heading"><div><h2>{{ $title }}</h2><p class="muted">{{ $note }} Last 30 days, grouped by the local date it was found.</p></div></div>
        @forelse($byDate as $date => $items)
            <h3 class="history-date">{{ \Carbon\CarbonImmutable::parse($date)->format('l, j F Y') }} <span class="muted">· {{ count($items) }} {{ count($items) === 1 ? 'item' : 'items' }}</span></h3>
            <div class="history-grid">
                @foreach($items as $item)
                    <article class="history-box history-{{ \Illuminate\Support\Str::slug($item['status']) }}">
                        <p class="eyebrow">{{ $item['kind'] === 'event' ? 'EVENT' : 'NEWS' }} · {{ $item['city'] }}</p>
                        <h4>{{ $item['name'] }}</h4>
                        <p><strong>@if($item['kind'] === 'event'){{ $item['starts_on'] === $item['ends_on'] ? \Carbon\CarbonImmutable::parse($item['starts_on'])->format('j M Y') : \Carbon\CarbonImmutable::parse($item['starts_on'])->format('j M').' – '.\Carbon\CarbonImmutable::parse($item['ends_on'])->format('j M Y') }}@else Published {{ \Carbon\CarbonImmutable::parse($item['published_on'])->format('j M Y') }}@endif</strong></p>
                        @if($item['venue'])<p class="muted">{{ $item['venue'] }}</p>@endif
                        <p><span class="pill {{ in_array($item['status'], ['Upcoming', 'Happening now'], true) ? 'good' : (in_array($item['status'], ['Ended', 'News'], true) ? 'neutral' : 'danger') }}">{{ $item['status'] }}</span></p>
                        <p>@foreach($item['sources'] as $source)<a href="{{ $source['url'] }}" target="_blank" rel="noopener noreferrer">{{ $source['publisher'] }} ↗</a>@if(! $loop->last) · @endif @endforeach</p>
                    </article>
                @endforeach
            </div>
        @empty
            <p class="muted">{{ $kind === 'news' ? 'No official local news qualified in the last 30 days for this selection.' : 'No verified events were found in the last 30 days for this selection.' }}</p>
        @endforelse
    </section>
@endforeach
    <section class="panel"><div class="panel-heading"><div><h2>Current verified items (detail)</h2></div></div></section>
    @forelse($events as $event)
        <section class="panel"><div class="panel-heading"><div><p class="eyebrow">{{ $event['city'] }} · {{ $event['kind'] }} · {{ $event['status'] }}</p><h2>{{ $event['name'] }}</h2><p>{{ implode(' · ', $event['properties']) }}</p></div></div>
            <div class="panel-heading"><div>
                <p>{{ $event['description'] }}</p>
                <p><strong>{{ $event['kind'] === 'event' ? $event['starts_on'].' — '.$event['ends_on'] : $event['published_on'] }}</strong> · {{ $event['timezone'] }}</p>
                @if($event['venue'])<p>Venue: {{ $event['venue'] }}</p>@endif
                @if($event['organizer'])<p>Organizer: {{ $event['organizer'] }}</p>@endif
                <p><a href="{{ $event['url'] }}" target="_blank" rel="noopener noreferrer">{{ $event['publisher'] }} ↗</a> · Checked {{ $event['checked_at'] }} {{ $event['timezone'] }}</p>
                <details><summary>Supporting source excerpts</summary>@foreach($event['excerpts'] as $excerpt)<blockquote>{{ $excerpt }}</blockquote>@endforeach</details>
            </div></div>
        </section>
    @empty
        <section class="panel"><div class="panel-heading"><p>No verified dated items are available for this selection yet. Research outcomes are shown below; this is not proof that no local events exist.</p></div></section>
    @endforelse
    <section class="panel"><div class="panel-heading"><h2>Today's research attempts</h2></div><div class="table-scroll"><table><thead><tr><th>City</th><th>Work</th><th>Result</th><th>Attempts</th></tr></thead><tbody>
        @forelse($tasks as $task)<tr><td>{{ $task->city }}</td><td>@if($task->url)<a href="{{ $task->url }}" target="_blank" rel="noopener noreferrer">Verify exact page ↗</a>@else Discover official pages @endif</td><td>{{ match($task->status) { 'running' => 'Processing', 'completed' => 'Check completed', 'failed' => 'Needs attention', default => 'Queued / retry scheduled' } }}@if($task->reason)<br>Source retrieval or verification did not complete; no unsupported facts were accepted.@endif</td><td>{{ $task->attempts }} / 2</td></tr>
        @empty<tr><td colspan="4">No event/news checks recorded today.</td></tr>@endforelse
    </tbody></table></div></section>
</main>
</body></html>
