@extends('content-studio.demo-layout')
@section('title', $publicArticle['title'])
@section('content')
<div class="demo-breadcrumb"><a href="{{ route('studio.demo') }}">The journal</a><span aria-hidden="true">/</span><a href="{{ route('studio.demo', ['city' => $story['city']]) }}#stories">{{ $story['city'] }}</a></div>
<header class="demo-story-header" aria-labelledby="story-title">
    <div class="demo-story-heading"><div class="demo-story-kicker"><span>{{ $story['category'] }}</span><span>{{ $story['city'] }}</span></div><h1 id="story-title" class="article-title">{{ $publicArticle['title'] }}</h1><p class="article-deck">{{ $publicArticle['excerpt'] }}</p><div class="demo-byline"><span class="demo-byline-mark" aria-hidden="true">9</span><div><strong>The 9bnb Journal</strong><span>{{ \Carbon\CarbonImmutable::parse($story['updated_at'])->format('j M Y') }} <span aria-hidden="true">·</span> {{ $story['reading_minutes'] }} min read</span></div><a href="#article" aria-label="Start reading this article">↓</a></div></div>
    <div class="demo-story-cover">@include('content-studio.demo-artwork', ['featured' => true])</div>
</header>
<div class="journal-layout demo-reading-layout">
    <div class="journal-main">
        @include('content-studio.public-article', ['publicArticle' => $publicArticle, 'showHeader' => false, 'timelySection' => null])
        <div class="demo-article-end"><span class="demo-end-mark" aria-hidden="true">✳</span><div><p>There’s another story around the corner.</p><a class="demo-text-link" href="{{ route('studio.demo') }}#articles">Discover more articles →</a></div></div>
    </div>
    <aside class="journal-sidebar" aria-label="In this article">
        <p class="eyebrow">TAKE A LOOK AROUND</p><h2>In this article</h2><nav aria-label="Article sections"><ol>@foreach($publicArticle['sections'] as $section)<li><a href="#journal-section-{{ $loop->index }}">{{ $section['heading'] }}</a></li>@endforeach</ol></nav>
        <div class="journal-stay"><p class="eyebrow">THE STAY BEHIND THE STORY</p><h2>{{ $story['property_title'] }}</h2><p>{{ $story['city'] }}@if($story['region']), {{ $story['region'] }}@endif</p><a href="{{ route('studio.demo.story', ['property' => $story['property']]) }}">About this stay <span aria-hidden="true">↗</span></a></div>
    </aside>
</div>
@include('content-studio.demo-events', ['events' => $events, 'heading' => 'Also happening in '.$story['city']])
@endsection
