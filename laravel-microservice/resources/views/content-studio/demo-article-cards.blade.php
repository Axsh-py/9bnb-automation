<section class="demo-stories demo-latest-articles" id="articles" aria-labelledby="articles-heading">
    <div class="demo-section-heading"><div><p class="eyebrow">{{ $eyebrow }}</p><h2 id="articles-heading">{{ $heading }}</h2></div><span>{{ count($articles) }} {{ count($articles) === 1 ? 'article' : 'articles' }}</span></div>
    <div class="demo-grid">
        @foreach($articles as $story)
            <article class="demo-card">
                <a class="demo-card-visual" href="{{ $story['url'] }}" aria-label="Read {{ $story['title'] }}">@include('content-studio.demo-artwork')</a>
                <div class="demo-card-copy">
                    <p class="demo-story-meta"><span>{{ $story['category'] }}</span><span>{{ \Carbon\CarbonImmutable::parse($story['updated_at'])->format('j M Y') }} · {{ $story['reading_minutes'] }} min read</span></p>
                    <h3><a href="{{ $story['url'] }}">{{ $story['title'] }}</a></h3><p class="demo-card-excerpt">{{ $story['excerpt'] }}</p>
                    <div class="demo-card-bottom"><span>{{ $story['city'] }}</span><a href="{{ $story['url'] }}" aria-label="Read article: {{ $story['title'] }}">Read article <span aria-hidden="true">↗</span></a></div>
                </div>
            </article>
        @endforeach
    </div>
</section>
