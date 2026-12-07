<!doctype html>
<html lang="{{ $publicArticle['locale'] }}">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="robots" content="noindex,nofollow">
    <title>{{ $publicArticle['title'] }} · 9bnb</title>
    <link rel="stylesheet" href="/content-studio/studio.css?v={{ filemtime(public_path('content-studio/studio.css')) }}">
    <link rel="stylesheet" href="/content-studio/journal.css?v={{ filemtime(public_path('content-studio/journal.css')) }}">
</head>
<body class="journal-page">
<header class="journal-masthead"><a href="https://9bnb.com" class="journal-brand" aria-label="9bnb home">9bnb<span>JOURNAL</span></a><span class="journal-tagline">Places, stays &amp; a little local perspective.</span><a class="journal-browse" href="https://9bnb.com">Explore stays <span aria-hidden="true">↗</span></a></header>
<div class="journal-preview-note">Website preview · This article is not published.</div>
<main class="journal-layout">
    <div class="journal-main">
        <div class="journal-location">{{ $destination->city ?? $destination->name ?? '' }} <span aria-hidden="true">/</span> {{ $readingMinutes ?? 1 }} min read</div>
        @if($heroImage ?? null)
            <figure class="journal-hero"><img src="{{ $heroImage }}" alt="Property photograph" fetchpriority="high" decoding="async"></figure>
        @endif
        @include('content-studio.public-article', ['publicArticle' => $publicArticle])
    </div>
    <aside class="journal-sidebar" aria-label="In this article">
        <p class="eyebrow">TAKE A LOOK AROUND</p><h2>In this story</h2>
        <nav aria-label="Article sections"><ol>@foreach($publicArticle['sections'] as $section)<li><a href="#journal-section-{{ $loop->index }}">{{ $section['heading'] }}</a></li>@endforeach</ol></nav>
        @if($propertyUrl ?? null)<div class="journal-stay"><p class="eyebrow">YOUR NEXT STAY</p><h2>See the property</h2><p>Find the current listing details and photos on 9bnb.</p><a href="{{ $propertyUrl }}" target="_blank" rel="noopener noreferrer">View property <span aria-hidden="true">↗</span></a></div>@endif
    </aside>
</main>
<footer class="journal-footer"><a href="https://9bnb.com" class="journal-brand">9bnb<span>JOURNAL</span></a><p>A closer look at the places you stay.</p><span>Travel stories by 9bnb</span></footer>
</body>
</html>
