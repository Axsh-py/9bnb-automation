@extends('content-studio.demo-layout')
@section('content')
<section class="demo-intro" aria-labelledby="journal-title">
    <div class="demo-intro-text"><p class="eyebrow"><span class="demo-small-line" aria-hidden="true"></span> STORIES FOR YOUR NEXT STAY</p><h1 id="journal-title">Stay somewhere.<br><em>Get to know it.</em></h1><p class="demo-intro-copy">A little more about where you’re going. Explore our stays, discover local places, and find a story to take with you.</p><a class="demo-intro-link" href="#stories">Find your next read <span aria-hidden="true">↗</span></a></div>
    <div class="demo-intro-poster demo-tone-2" aria-label="Decorative travel illustration"><span class="demo-poster-top">A LITTLE LOCAL PERSPECTIVE <span aria-hidden="true">✳</span></span>@include('content-studio.demo-illustration')<span class="demo-poster-bottom"><span>Places worth<br><em>knowing.</em></span><span>THE<br>MEXICO<br>EDITION</span></span></div>
</section>
<section class="demo-stories" id="stories" aria-labelledby="stories-title">
    <div class="demo-section-heading"><div><p class="eyebrow">THE COLLECTION</p><h2 id="stories-title">Find your next read.</h2></div><span>{{ count($destinations) }} destinations to explore</span></div>
    <form class="demo-filters" method="get" action="{{ route('studio.demo') }}" role="search">
        <div class="demo-search"><label for="journal-search">Find a place or stay</label><input id="journal-search" name="q" type="search" maxlength="120" placeholder="Try Cancún, Hacienda…" value="{{ $search }}"></div>
        <div><label for="journal-city">Destination</label><select name="city" id="journal-city"><option value="">All destinations</option>@foreach($destinations as $destination)<option value="{{ $destination }}" @selected($city === $destination)>{{ $destination }}</option>@endforeach</select></div>
        <button type="submit" class="demo-button">Explore stories <span aria-hidden="true">→</span></button>
        @if($search !== '' || $city !== '')<a class="demo-clear" href="{{ route('studio.demo') }}#stories">Clear filters</a>@endif
    </form>
    <nav class="demo-destination-pills" aria-label="Browse destinations">
        <a href="{{ route('studio.demo', array_filter(['q' => $search])) }}#stories" @if($city === '') aria-current="page" @endif>All places</a>
        @foreach($destinations as $destination)<a href="{{ route('studio.demo', array_filter(['city' => $destination, 'q' => $search])) }}#stories" @if($city === $destination) aria-current="page" @endif>{{ $destination }}</a>@endforeach
    </nav>
    @if($errors->any())<p class="demo-form-error" role="alert">{{ $errors->first() }}</p>@endif
    <div id="demo-content">
        <p class="demo-result-count">{{ $stories->total() }} {{ $stories->total() === 1 ? 'story' : 'stories' }}{{ $city !== '' ? ' in '.$city : ' in the journal' }} <span>Stories, stays &amp; local discoveries</span></p>
        @if($stories->isEmpty())
            <div class="demo-empty"><span class="demo-empty-mark" aria-hidden="true">↗</span><h3>{{ $search !== '' || $city !== '' ? 'A different place, perhaps?' : 'The first story is on its way.' }}</h3><p>{{ $search !== '' || $city !== '' ? 'No stays match these filters. Explore all destinations to find a story.' : 'Stories will appear here automatically when they are ready.' }}</p><a href="{{ route('studio.demo') }}" class="demo-text-link">Explore the journal →</a></div>
        @else
            <div class="demo-grid">
                @foreach($stories as $story)
                    @php($featured = $loop->first && $stories->currentPage() === 1 && $search === '' && $city === '' && ! isset($story['archive_kind']))
                    <article class="demo-card {{ $featured ? 'demo-featured' : '' }}" data-property="{{ $story['property'] }}">
                        <a class="demo-card-visual" href="{{ $story['url'] }}" aria-label="Read {{ $story['title'] }}">@include('content-studio.demo-artwork')</a>
                        <div class="demo-card-copy">
                            <p class="demo-story-meta"><span>{{ $featured ? 'LATEST STORY' : $story['category'] }}</span><span>{{ $story['available'] ? $story['reading_minutes'].' min read' : 'Coming soon' }}</span></p>
                            <h3><a href="{{ $story['url'] }}">{{ $story['title'] }}</a></h3><p class="demo-card-excerpt">{{ $story['excerpt'] }}</p>
                            <div class="demo-card-bottom"><span>{{ $story['property_title'] }}</span><a href="{{ $story['url'] }}" aria-label="{{ $story['available'] ? 'Read story' : 'View stay' }}: {{ $story['title'] }}">{{ $story['available'] ? 'Read story' : 'View stay' }} <span aria-hidden="true">↗</span></a></div>
                        </div>
                    </article>
                @endforeach
            </div>
            @if($stories->hasPages())<nav class="demo-pagination" aria-label="Story pages">@if($stories->previousPageUrl())<a href="{{ $stories->previousPageUrl() }}#stories">← Previous</a>@endif<span>Page {{ $stories->currentPage() }} of {{ $stories->lastPage() }}</span>@if($stories->nextPageUrl())<a href="{{ $stories->nextPageUrl() }}#stories">Next →</a>@endif</nav>@endif
        @endif
    </div>
</section>
<aside class="demo-closing"><span class="demo-closing-mark" aria-hidden="true">✳</span><div><p class="eyebrow">A LITTLE LOCAL PERSPECTIVE</p><p>The stay is just<br><em>the beginning.</em></p></div><div><p>Come for a place to stay.<br>Leave with a little more to remember.</p><a href="#stories">Explore the journal <span aria-hidden="true">↗</span></a></div></aside>
@endsection
