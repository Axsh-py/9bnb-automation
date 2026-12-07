<article class="article-card public-article" id="article" lang="{{ $publicArticle['locale'] }}">
    @if($showHeader ?? true)
    <p class="eyebrow">THE 9BNB JOURNAL</p>
    <h1 class="article-title">{{ $publicArticle['title'] }}</h1>
    <p class="article-deck">{{ $publicArticle['excerpt'] }}</p>
    @endif
    @if($publicArticle['timely_notice'] ?? null)<p class="notice" role="status">{{ $publicArticle['timely_notice'] }}</p>@endif
    @if($publicArticle['quality_notice'] ?? null)<p class="notice" role="status">{{ $publicArticle['quality_notice'] }}</p>@endif
    <div class="article-body">
        @foreach ($publicArticle['sections'] as $section)
            <section id="journal-section-{{ $loop->index }}">
                <h2>{{ $section['heading'] }}</h2>
                @foreach ($section['paragraphs'] as $paragraph)
                    @if ($paragraph['heading'])<h3>{{ $paragraph['heading'] }}</h3>@endif
                    <p>{{ $paragraph['text'] }}</p>
                    @foreach ($paragraph['links'] as $link)
                        <p class="editorial-link"><a href="{{ $link['url'] }}" target="_blank" rel="noopener noreferrer">{{ $link['label'] }} <span aria-hidden="true">↗</span></a></p>
                    @endforeach
                @endforeach
            </section>
        @endforeach
        @if ($timelySection ?? null)
            <section class="journal-whats-on" id="journal-whats-on" aria-labelledby="whats-on-title">
                <p class="eyebrow">ON THE LOCAL CALENDAR</p>
                <h2 id="whats-on-title">{{ $timelySection['heading'] }}</h2>
                @foreach ($timelySection['paragraphs'] as $paragraph)<p>{{ $paragraph }}</p>@endforeach
                <footer class="journal-whats-on-footer">
                    <p>Programme checked {{ \Carbon\CarbonImmutable::parse($timelySection['updated_at'])->setTimezone($timelySection['timezone'])->format('j F Y') }} (local date). Check the organiser’s announcement for changes before making plans.</p>
                    @foreach ($timelySection['sources'] as $source)<a href="{{ $source['url'] }}" target="_blank" rel="noopener noreferrer">{{ $source['label'] }} — official announcement <span aria-hidden="true">↗</span></a>@endforeach
                </footer>
            </section>
        @endif
        @if ($publicArticle['sources'])
            <section class="public-sources" aria-label="Sources">
                <h2>Sources</h2>
                <ul>@foreach ($publicArticle['sources'] as $source)<li><a href="{{ $source['url'] }}" target="_blank" rel="noopener noreferrer">{{ $source['label'] }}</a></li>@endforeach</ul>
            </section>
        @endif
    </div>
</article>
