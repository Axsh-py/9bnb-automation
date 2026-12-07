@extends('content-studio.demo-layout')
@section('title', $story['title'])
@section('content')
<div class="demo-breadcrumb"><a href="{{ route('studio.demo') }}">The journal</a><span aria-hidden="true">/</span><a href="{{ route('studio.demo', ['city' => $story['city']]) }}#stories">{{ $story['city'] }}</a></div>
@if($publicArticle)
<header class="demo-story-header" aria-labelledby="story-title">
    <div class="demo-story-heading"><div class="demo-story-kicker"><span>{{ $story['category'] }}</span><span>{{ $story['city'] }}</span></div><h1 id="story-title" class="article-title">{{ $publicArticle['title'] }}</h1><p class="article-deck">{{ $publicArticle['excerpt'] }}</p><div class="demo-byline"><span class="demo-byline-mark" aria-hidden="true">9</span><div><strong>The 9bnb Journal</strong><span>{{ \Carbon\CarbonImmutable::parse($story['updated_at'])->format('j M Y') }} <span aria-hidden="true">·</span> {{ $story['reading_minutes'] }} min read</span></div><a href="#article" aria-label="Start reading this story">↓</a></div></div>
    <div class="demo-story-cover">@include('content-studio.demo-artwork', ['featured' => true])</div>
</header>
<details class="demo-mobile-contents"><summary>In this story <span aria-hidden="true">+</span></summary><nav aria-label="Mobile article sections">@foreach($publicArticle['sections'] as $section)<a href="#journal-section-{{ $loop->index }}">{{ $section['heading'] }}</a>@endforeach @if($timelySection)<a href="#journal-whats-on">{{ $timelySection['heading'] }}</a>@endif</nav></details>
<div class="journal-layout demo-reading-layout">
    <div class="journal-main">
        @include('content-studio.public-article', ['publicArticle' => $publicArticle, 'showHeader' => false])
        <div class="demo-article-end"><span class="demo-end-mark" aria-hidden="true">✳</span><div><p>There’s another story around the corner.</p><a class="demo-text-link" href="{{ route('studio.demo') }}#stories">Discover more stories →</a></div></div>
    </div>
    <aside class="journal-sidebar" aria-label="In this story">
        <p class="eyebrow">TAKE A LOOK AROUND</p><h2>In this story</h2><nav aria-label="Article sections"><ol>@foreach($publicArticle['sections'] as $section)<li><a href="#journal-section-{{ $loop->index }}">{{ $section['heading'] }}</a></li>@endforeach @if($timelySection)<li><a href="#journal-whats-on">{{ $timelySection['heading'] }}</a></li>@endif</ol></nav>
        <div class="journal-stay"><p class="eyebrow">THE STAY BEHIND THE STORY</p><h2>{{ $story['property_title'] }}</h2><p>{{ $story['city'] }}@if($story['region']), {{ $story['region'] }}@endif</p><a href="{{ route('studio.demo', ['city' => $story['city']]) }}#stories">More from this destination <span aria-hidden="true">↗</span></a></div>
    </aside>
</div>
@else
<section class="demo-pending"><p class="eyebrow">{{ $story['city'] }}</p><h1>{{ $story['property_title'] }}</h1><p>A new story for this stay is being prepared.</p><p>This page will offer the latest checked story when it is ready.</p><a class="demo-button" href="{{ route('studio.demo') }}#stories">Explore other stories →</a></section>
@endif
@if($moreArticles !== [])
    @include('content-studio.demo-article-cards', ['articles' => $moreArticles, 'eyebrow' => 'MORE FROM THIS STAY', 'heading' => 'More articles about '.$story['city']])
@endif
@include('content-studio.demo-events', ['events' => $events, 'heading' => 'What’s on in '.$story['city']])
@endsection
