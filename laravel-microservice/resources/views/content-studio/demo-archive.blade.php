@extends('content-studio.demo-layout')
@section('title', $story['title'])
@section('content')
<div class="demo-breadcrumb"><a href="{{ route('studio.demo') }}">The journal</a><span aria-hidden="true">/</span><a href="{{ route('studio.demo', ['city' => $story['city']]) }}#stories">{{ $story['city'] }}</a><span aria-hidden="true">/</span><span>Archive</span></div>
<header class="demo-story-header" aria-labelledby="story-title">
    <div class="demo-story-heading"><div class="demo-story-kicker"><span>{{ $story['category'] }}</span><span>{{ $story['city'] }}</span></div><h1 id="story-title" class="article-title">{{ $story['title'] }}</h1><div class="demo-byline"><span class="demo-byline-mark" aria-hidden="true">9</span><div>@if($story['archive_kind'] === 'edition')<strong>{{ \Carbon\CarbonImmutable::parse($story['local_date'])->format('j F Y') }} edition</strong>@else<strong>The 9bnb Journal · Archive</strong>@endif<span>Written {{ \Carbon\CarbonImmutable::parse($story['updated_at'])->format('j M Y') }} <span aria-hidden="true">·</span> {{ $story['reading_minutes'] }} min read</span></div><a href="#article" aria-label="Start reading">↓</a></div></div>
    <div class="demo-story-cover">@include('content-studio.demo-artwork', ['featured' => true])</div>
</header>
@if($story['archive_kind'] === 'edition')
<p class="demo-archive-notice" role="note">{{ \Carbon\CarbonImmutable::parse($story['local_date'])->format('j F Y') }} edition: written on {{ \Carbon\CarbonImmutable::parse($story['updated_at'])->format('j F Y') }} from research verified on {{ \Carbon\CarbonImmutable::parse($story['local_date'])->format('j F Y') }}. It describes what was announced then; the event dates may have passed. Check the organiser before making plans.</p>
@else
<p class="demo-archive-notice" role="note">From the archive: written on {{ \Carbon\CarbonImmutable::parse($story['updated_at'])->format('j F Y') }} for the local calendar of {{ \Carbon\CarbonImmutable::parse($story['local_date'])->format('j F Y') }}. It is kept as a record of what was announced then; the event dates may have passed. Check the organiser before making plans.</p>
@endif
<div class="journal-layout demo-reading-layout">
    <div class="journal-main">
        @if($publicArticle)
            @include('content-studio.public-article', ['publicArticle' => $publicArticle, 'showHeader' => false, 'timelySection' => null])
        @else
            <article class="article-card public-article" id="article">
                <div class="article-body">
                    @if($story['archive_kind'] === 'edition')
                        @if($story['excerpt'])<p class="article-deck">{{ $story['excerpt'] }}</p>@endif
                        @foreach($story['content']['sections'] as $section)<section id="journal-section-{{ $loop->index }}"><h2>{{ $section['heading'] }}</h2>@foreach($section['paragraphs'] as $paragraph)<p>{{ $paragraph['text'] }}</p>@endforeach</section>@endforeach
                    @else
                        <section id="journal-section-0"><h2>{{ $story['title'] }}</h2>@foreach($story['content']['paragraphs'] as $paragraph)<p>{{ $paragraph }}</p>@endforeach</section>
                    @endif
                    @if($story['content']['sources'])
                        <section class="public-sources" aria-label="Sources"><h2>Sources</h2><ul>@foreach($story['content']['sources'] as $source)<li><a href="{{ $source['url'] }}" target="_blank" rel="noopener noreferrer">{{ $source['label'] }}@if($story['archive_kind'] !== 'edition') — official announcement @endif</a></li>@endforeach</ul></section>
                    @endif
                </div>
            </article>
        @endif
        <div class="demo-article-end"><span class="demo-end-mark" aria-hidden="true">✳</span><div><p>There’s another story around the corner.</p><a class="demo-text-link" href="{{ route('studio.demo') }}#stories">Discover more stories →</a></div></div>
    </div>
    <aside class="journal-sidebar" aria-label="About this piece">
        <p class="eyebrow">THE STAY BEHIND THE STORY</p><h2>{{ $story['property_title'] }}</h2><p>{{ $story['city'] }}@if($story['region']), {{ $story['region'] }}@endif</p><a href="{{ route('studio.demo.story', ['property' => $story['property']]) }}">About this stay <span aria-hidden="true">↗</span></a>
    </aside>
</div>
@endsection
