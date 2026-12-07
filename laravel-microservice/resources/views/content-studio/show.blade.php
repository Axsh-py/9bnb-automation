<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="robots" content="noindex,nofollow">
    <title>{{ $property?->title ?? $destination->name }} · AI Content Studio · 9bnb</title>
    <link rel="stylesheet" href="/content-studio/studio.css?v={{ filemtime(public_path('content-studio/studio.css')) }}">
    <script src="/content-studio/studio.js" defer></script>
</head>
<body>
<a href="#article" class="skip">Skip to article</a>
<header class="topbar">
    <div class="brand"><img src="/content-studio/9bnb-logo.png" alt="9bnb"><span class="divider"></span><span>AI Content Studio</span></div>
    <span class="workspace"><span class="status-dot"></span> Private review workspace</span>
</header>
<main class="studio">
    <div class="breadcrumb">Content studio <span>/</span> Blog articles <span>/</span> <strong>{{ $property?->title ?? $destination->name }}</strong></div>
    <div class="page-heading">
        <div><p class="eyebrow">AI CONTENT STUDIO</p><p class="workspace-title">{{ $property?->title ?? $destination->name }}</p><p class="subheading">{{ $destination->city ?: $destination->name }}, {{ $destination->region }} · Your story, ready for review.</p></div>
        <div class="workflow-actions"><a class="button button-secondary" href="{{ $editorialPreview }}" target="_blank" rel="noopener noreferrer">Editorial preview</a><a class="button" href="{{ $download }}"><span aria-hidden="true">↓</span> Download draft</a><button class="button button-secondary" type="button" data-print-draft>Print / Save PDF</button></div>
    </div>
    <section class="summary" aria-label="Content summary">
        <div class="property-badge" aria-hidden="true">⌂</div>
        <div class="summary-property"><span class="label">FEATURED PROPERTY</span><h2>{{ $property?->title ?? 'Destination story' }}</h2><p>{{ $destination->city ?: $destination->name }}, {{ $destination->region }}, {{ $destination->country }}</p></div>
        <div class="summary-detail"><span class="label">CONTENT TYPE</span><strong>{{ $draft->content_type === 'article' ? 'Blog article' : ucwords(str_replace('_', ' ', $draft->content_type)) }}</strong><span>AI-generated draft</span></div>
        <div class="summary-detail"><span class="label">LAST GENERATED</span><strong>{{ $draft->created_at->format('d M Y') }}</strong><span>{{ $draft->word_count }} words · {{ max(1, (int) ceil($draft->word_count / 220)) }} min read</span></div>
        <div class="summary-status"><span class="status-pill"><span class="status-dot"></span> Ready for review</span><span>Not published</span></div>
    </section>
    <nav class="section-nav" aria-label="Draft sections"><a class="active" href="#article">Article preview</a>@if ($plan)<a href="#seo">SEO preview</a>@endif<a href="#research">Sources & grounding</a></nav>
    <div class="workspace-grid">
        <div class="content-column">
            @if ($heroImage)<figure class="property-hero"><img src="{{ $heroImage }}" alt="{{ $property->title }} property photo" loading="lazy" decoding="async" referrerpolicy="no-referrer" data-property-photo></figure>@endif
            @include('content-studio.public-article', ['publicArticle' => $publicArticle])
            @if ($plan)
            <section class="seo-card card" id="seo">
                <div class="card-heading"><div><span class="eyebrow">SEARCH APPEARANCE</span><h2>SEO preview</h2></div><span class="subtle-pill">{{ strtoupper($plan->locale) }}</span></div>
                <div class="search-preview" lang="{{ $plan->locale }}"><div class="search-brand"><span class="search-icon">9</span><div>9bnb<small>9bnb.com › blog</small></div></div><h3>{{ $plan->response['seo_title']['text'] }}</h3><p>{{ str_replace('**', '', $plan->response['meta_description']['text']) }}</p></div>
                <dl class="seo-details"><div><dt>Content language</dt><dd>{{ strtoupper($draft->locale) }}</dd></div><div><dt>Proposed slug</dt><dd>{{ $plan->slug_candidate ?? 'Existing URL preserved' }}</dd></div><div><dt>Search intent</dt><dd>{{ ucfirst($plan->response['search_intent']) }}</dd></div><div><dt>Primary topic</dt><dd>{{ $plan->response['primary_topic']['text'] }}</dd></div></dl>
                @if ($plan->response['supporting_topics'])<div class="topics">@foreach ($plan->response['supporting_topics'] as $topic)<span>{{ $topic['text'] }}</span>@endforeach</div>@endif
                <details class="seo-outline"><summary>View saved SEO details and article structure</summary><p>Proposed slug: {{ $plan->slug_candidate ?? 'Existing URL preserved' }}</p><h3>{{ $plan->response['h1']['text'] }}</h3>@foreach ($plan->response['outline'] as $heading)<p>{{ $heading['h2']['text'] }}</p>@foreach ($heading['h3'] as $subheading)<p class="outline-child">{{ $subheading['text'] }}</p>@endforeach @endforeach</details>
                <p class="help-text">This search preview uses the saved SEO plan. The article remains an unpublished draft.</p>
            </section>
            @endif
        </div>
        <aside>
            <section class="trust-card card" id="research">
                <h2>View evidence</h2><p>Semantic grounding: {{ $semanticStatus }}</p>
                <details class="evidence paragraph-audit"><summary>Paragraph citations and property facts</summary>
                    @foreach ($draft->sections as $section)
                        @foreach ($section->paragraphs as $pi => $paragraph)
                            <details class="citation-evidence"><summary>{{ $section->heading }} · Paragraph {{ $pi + 1 }}</summary>
                                <p>{{ $paragraph }}</p>
                                @foreach ($localGuide['paragraph_evidence'][$section->position][$pi] ?? [] as $fact)
                                    <p><strong>{{ $fact['kind'] }} · {{ $fact['label'] }}</strong><br>{{ is_array($fact['value']) ? implode(', ', $fact['value']) : $fact['value'] }}</p>
                                @endforeach
                                @foreach ($localGuide['paragraph_links'][$section->position][$pi] ?? [] as $link)
                                    <p><a href="{{ $link['url'] }}" target="_blank" rel="noopener noreferrer">{{ $link['source_title'] }}</a></p>
                                    @foreach ($link['supports'] as $support)
                                        <strong>Supporting passage: {{ $support['name'] }}</strong>
                                        @if ($support['locate_url'])<p><a href="{{ $support['locate_url'] }}" target="_blank" rel="noopener noreferrer">Find this place on the source page</a></p>@endif
                                        @foreach ($support['excerpts'] as $excerpt)<blockquote>{{ $excerpt }}</blockquote>@endforeach
                                    @endforeach
                                    <p>Source checked {{ \Carbon\CarbonImmutable::parse($link['checked_at'])->format('d M Y') }}</p>
                                @endforeach
                            </details>
                        @endforeach
                    @endforeach
                </details>
                @if ($localGuide['status'] !== 'not_requested')
                    <h2>Local guide research</h2><p>{{ $localGuide['verified_count'] }} verified local evidence items</p>
                    @if ($localGuide['quality']['warning'] ?? null)<p class="source-quality-warning" role="note">{{ $localGuide['quality']['warning'] }}</p>@endif
                    @if ($localGuide['verified_count'] === 0)<p>Local guide evidence unavailable. This draft can use recorded property facts.</p>@endif
                    @foreach ($localGuide['groups'] as $label => $count)<p>{{ $label }}: {{ $count }}</p>@endforeach
                    @foreach ($localGuide['items'] as $item)
                        <details class="evidence"><summary>{{ $item['name'] }}</summary><p>{{ $item['description'] }}</p>
                            <p>Category: {{ $item['category'] }} · Operating status: {{ $item['operating_status'] }}</p>
                            <p>{{ $item['distance_meters'] === null ? 'Destination-level evidence; no measured property distance.' : $item['distance_meters'].' m straight-line distance from verified coordinates.' }}</p>
                            <p>{{ $item['geography_excerpt'] }}</p>
                            <p>Checked: {{ \Carbon\CarbonImmutable::parse($item['checked_at'])->format('d M Y') }}{{ $item['fresh_now'] ? '' : ' · Historical evidence; a fresh check is needed before publication.' }}</p>
                            <p>{{ $item['source_title'] }}</p><a href="{{ $item['source_url'] }}" target="_blank" rel="noopener noreferrer">{{ $item['source_type'] }} · {{ $item['publisher'] }}</a>
                            @foreach ($item['excerpts'] as $excerpt)<blockquote>{{ $excerpt }}</blockquote>@endforeach
                        </details>
                    @endforeach
                @endif
                <div class="trust-icon" aria-hidden="true">✓</div><span class="eyebrow">VERIFIED RESEARCH</span><h2>Information you can trace.</h2><p>{{ $claims->isNotEmpty() || $localGuide['verified_count'] > 0 ? 'Grounded in verified destination research and recorded property details.' : 'Grounded in recorded property details. No destination research claims are cited in this draft.' }}</p>
                <div class="trust-stats"><div><strong>{{ $sourceCount }}</strong><span>Verified {{ $sourceCount === 1 ? 'source' : 'sources' }}</span></div><div><strong>{{ $claims->count() + $localGuide['verified_count'] }}</strong><span>Evidence items</span></div></div>
                @if ($domains->isNotEmpty())<span class="label">SOURCE DOMAINS</span>@foreach ($domains as $domain)<div class="source-domain"><span aria-hidden="true">↗</span>{{ preg_replace('/^www\./', '', $domain) }}<span class="verified-label">Verified</span></div>@endforeach @endif
                @if ($claims->isNotEmpty())<details class="evidence"><summary>Read the verified evidence</summary>@foreach ($claims as $claim)<blockquote>{{ str_replace('**', '', $claim->statement) }}</blockquote><span class="evidence-type">{{ $claim->event_date ? 'Dated destination evidence' : 'Evergreen destination context' }}</span>@endforeach</details>@endif
            </section>
            @if ($property)
            <section class="property-card card"><span class="eyebrow">THE STAY BEHIND THE STORY</span><h2>{{ $property->title }}</h2><p>{{ $property->property_type }} · {{ ucfirst($property->listing_type) }} listing</p><div class="property-facts">@foreach (['bedrooms' => 'Bedrooms', 'bathrooms' => 'Bathrooms', 'guest_capacity' => 'Guests'] as $field => $label)@if ($property->{$field} !== null)<div><strong>{{ (float) $property->{$field} }}</strong><span>{{ $label }}</span></div>@endif @endforeach</div><div class="amenities">@foreach (array_slice($property->amenities ?? [], 0, 6) as $amenity)<span>{{ $amenity }}</span>@endforeach</div><p class="help-text">From the property snapshot used to generate this draft.</p></section>
            @endif
            <section class="review-note"><span class="review-icon" aria-hidden="true">◷</span><div><h2>One step before the world sees it.</h2><p>Review the story, property details and SEO before publication. Download a copy to share editorial feedback.</p><span>Human review required</span></div></section>
        </aside>
    </div>
    <footer class="studio-footer"><span>9bnb · AI Content Studio</span><span>Private draft preview · Not a published page</span></footer>
</main>
</body>
</html>
