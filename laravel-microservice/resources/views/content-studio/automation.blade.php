<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <meta name="robots" content="noindex,nofollow">
    <title>AI Content Automation · 9bnb</title>
    <link rel="stylesheet" href="{{ asset('content-studio/automation.css') }}?v={{ filemtime(public_path('content-studio/automation.css')) }}">
    <script src="{{ asset('content-studio/automation.js') }}?v={{ filemtime(public_path('content-studio/automation.js')) }}" defer></script>
</head>
<body data-api="{{ $links['index'] }}" data-review-api="{{ $links['review'] }}" data-can-review="{{ $grant->can_review ? 'true' : 'false' }}" data-session-access="{{ ($sessionAccess ?? false) ? 'true' : 'false' }}" data-login="{{ route('login', absolute: false) }}">
    <header class="topbar"><a class="brand" href="{{ ($sessionAccess ?? false) ? route('studio.home') : '#' }}">9bnb<span>CONTENT STUDIO</span></a><span class="private">Private workspace · {{ ($sessionAccess ?? false) ? auth('studio')->user()->name : $grant->reviewer }}</span>@if($sessionAccess ?? false)<form method="post" action="{{ route('studio.logout') }}">@csrf<button class="secondary" type="submit">Sign out</button></form>@endif</header>
    <nav class="studio-tabs" aria-label="Content Studio sections">
        <button type="button" class="tab" data-tab="review" aria-current="page">1. Review queue <span class="tab-count" id="review-count"></span></button>
        <button type="button" class="tab" data-tab="overview">2. Properties</button>
        @if($sessionAccess ?? false)
            <a class="tab" href="{{ route('studio.events') }}">3. Events &amp; News</a>
            <a class="tab" href="{{ route('studio.articles') }}">4. Articles</a>
            <a class="tab" href="{{ route('studio.demo') }}" target="_blank" rel="noopener noreferrer">5. Demo website ↗</a>
        @endif
    </nav>
    <main>
        <p id="feedback" role="status" aria-live="polite"></p>
        <p id="scheduler-status" class="notice" role="status" aria-live="polite">Checking scheduled automation...</p>
        <section id="review" aria-label="Review queue">
            <div class="page-heading"><div><p class="eyebrow">YOUR WORK TODAY</p><h1>Review queue</h1><p class="muted">Everything that needs your decision, across all properties. Choose a topic, then read and approve the article. Approved articles appear on the demo website only; 9bnb.com publishing is off.</p></div><button id="review-refresh" class="secondary">Refresh</button></div>
            <section id="review-health" class="health-panel" role="status" aria-live="polite"><strong>Checking the system…</strong></section>
            <div class="cards" id="review-summary" aria-label="Review summary"></div>
            <section class="panel"><div class="panel-heading"><div><h2>Step 1 · Choose today's topics</h2><p class="muted">Verified topic options for each property. The AI suggestion is advice only; nothing is written until you choose.</p></div></div><div id="review-choose"></div></section>
            <section class="panel"><div class="panel-heading"><div><h2>Step 2 · Read and approve articles</h2><p class="muted">Articles written from the topics you chose, with their fact check and sources.</p></div></div><div id="review-articles"></div></section>
            <section class="panel"><div class="panel-heading"><div><h2>Nothing to do today</h2><p class="muted">Properties without a topic or article today, and the plain reason.</p></div></div><div class="table-scroll"><table><thead><tr><th>Property</th><th>Today</th><th>Next events &amp; news research</th><th>Next article check</th></tr></thead><tbody id="review-idle"></tbody></table></div></section>
        </section>
        <section id="overview" hidden aria-label="Properties">
            <div class="page-heading"><div><p class="eyebrow">PROPERTY CONTENT</p><h1>Properties</h1><p class="muted">Each property's status. Open one to see its full daily history, research and articles.</p></div><button id="refresh" class="secondary">Refresh status</button></div>
            <div class="cards" id="summary" aria-label="Property summary"></div>
            <section class="panel"><div class="panel-heading"><div><h2>Your properties</h2><p class="muted" id="observed">Loading current backend state…</p></div><span class="pill neutral" id="sla">Content freshness</span></div>
                <div class="table-scroll"><table><caption class="sr-only">Current content status for each received property</caption><thead><tr><th>Property</th><th>Destination</th><th>Daily article today</th><th>Research / evidence</th><th>Property guide</th><th>Action</th></tr></thead><tbody id="properties"></tbody></table></div>
                <div class="pagination"><button id="previous" class="secondary" disabled>Previous</button><span id="page-label"></span><button id="next" class="secondary" disabled>Next</button></div>
            </section>
        </section>
        <section id="detail" hidden aria-label="Property content review"><button id="back" class="text-button">← All properties</button><div id="property-detail"></div></section>
        <footer>Times are displayed in your local timezone. Status comes from saved backend activity.<br>@if($sessionAccess ?? false)Your workspace is private. You can return here from the main URL.@else This private link expires {{ \Carbon\CarbonImmutable::parse($grant->expires_at)->utc()->format('d M Y, H:i') }} UTC.@endif</footer>
    </main>
</body>
</html>
