<!doctype html>
<html lang="{{ $publicArticle['locale'] ?? 'en' }}">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="robots" content="noindex,nofollow,noarchive">
    <title>@yield('title', 'The Journal') · 9bnb Demo</title>
    <link rel="stylesheet" href="/content-studio/studio.css?v={{ filemtime(public_path('content-studio/studio.css')) }}">
    <link rel="stylesheet" href="/content-studio/journal.css?v={{ filemtime(public_path('content-studio/journal.css')) }}">
    <link rel="stylesheet" href="/content-studio/demo.css?v={{ filemtime(public_path('content-studio/demo.css')) }}">
    <script src="/content-studio/demo.js?v={{ filemtime(public_path('content-studio/demo.js')) }}" defer></script>
</head>
<body class="journal-page demo-page" data-revision="{{ $revision }}" data-updates-url="{{ $updatesUrl }}" data-demo-index="{{ request()->routeIs('studio.demo') ? 'true' : 'false' }}">
<div class="demo-reading-progress" aria-hidden="true"><span id="demo-reading-progress"></span></div>
<a class="demo-skip" href="#main">Skip to content</a>
<div class="demo-ribbon"><strong>DEMO WEBSITE</strong><span>Real saved stories. Not published on 9bnb.com.</span></div>
<header class="journal-masthead">
    <a href="{{ route('studio.demo') }}" class="journal-brand" aria-label="9bnb demo journal home">9bnb<span>THE JOURNAL</span></a>
    <nav class="demo-nav" aria-label="Main navigation"><a href="{{ route('studio.demo') }}">Journal</a><a href="{{ route('studio.demo') }}#stories">Destinations</a></nav>
    <a class="journal-browse" href="{{ route('studio.dashboard') }}">Content Studio <span aria-hidden="true">↗</span></a>
</header>
<div class="demo-update" id="demo-update" role="status" aria-live="polite" hidden><span id="demo-update-message">A new story is ready.</span><button type="button" id="demo-reload">Show latest version</button></div>
<main id="main" tabindex="-1">@yield('content')</main>
<footer class="journal-footer">
    <a href="{{ route('studio.demo') }}" class="journal-brand">9bnb<span>THE JOURNAL</span></a>
    <p>A closer look at the places you stay.</p>
    <a href="{{ route('studio.dashboard') }}">Back to Content Studio ↗</a>
</footer>
</body>
</html>
