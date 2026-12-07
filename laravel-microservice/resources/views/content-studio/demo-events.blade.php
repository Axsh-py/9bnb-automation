<section class="demo-stories demo-whats-on" id="whats-on" aria-labelledby="whats-on-heading">
    <div class="demo-section-heading"><div><p class="eyebrow">WHAT’S ON</p><h2 id="whats-on-heading">{{ $heading }}</h2></div><span>Checked against official sources</span></div>
    @if($events === [])
        <p class="demo-result-count">No current verified events or news right now. <span>This list refreshes after each daily check.</span></p>
    @else
        @foreach([['event', 'Events'], ['news', 'Local news']] as [$kind, $title])
            @php $group = array_values(array_filter($events, fn ($event) => $event['kind'] === $kind)); @endphp
            @if($group !== [])
                <h3 class="demo-event-group">{{ $title }}</h3>
                <ul class="demo-event-list">
                    @foreach($group as $event)
                        @php($start = \Carbon\CarbonImmutable::parse($event['kind'] === 'event' ? $event['starts_on'] : $event['published_on']))
                        <li class="demo-event">
                            <div class="demo-event-date" aria-hidden="true"><strong>{{ $start->format('j') }}</strong><span>{{ $start->format('M') }}</span></div>
                            <div class="demo-event-copy">
                                <p class="demo-story-meta"><span>{{ $event['kind'] === 'event' ? 'Event' : 'News' }}</span><span>{{ $event['city'] }}</span></p>
                                <h3>{{ $event['name'] }}</h3>
                                <p class="demo-event-when">
                                    @if($event['kind'] === 'event')
                                        {{ $event['starts_on'] === $event['ends_on'] ? $start->format('j F Y') : $start->format('j F Y').' – '.\Carbon\CarbonImmutable::parse($event['ends_on'])->format('j F Y') }}@if($event['venue']) · {{ $event['venue'] }}@endif
                                    @else
                                        Published {{ $start->format('j F Y') }}
                                    @endif
                                </p>
                                <p class="demo-event-source">@foreach($event['sources'] as $source)<a href="{{ $source['url'] }}" target="_blank" rel="noopener noreferrer">{{ $source['publisher'] }} <span aria-hidden="true">↗</span></a>@endforeach <span>Checked {{ $event['checked_at'] }} local time</span></p>
                            </div>
                        </li>
                    @endforeach
                </ul>
            @endif
        @endforeach
        <p class="demo-event-note">Schedules can change, so check the organiser’s announcement before making plans. News reports what was announced. Citywide and regional items are not necessarily close to a stay.</p>
    @endif
</section>
