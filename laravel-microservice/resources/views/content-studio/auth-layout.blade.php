<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <meta name="robots" content="noindex,nofollow">
    <title>@yield('title') · 9bnb Content Studio</title>
    <link rel="stylesheet" href="{{ asset('content-studio/auth.css') }}">
</head>
<body>
    <main class="auth-shell">
        <section class="intro" aria-label="9bnb Content Studio">
            <a class="brand" href="{{ route('studio.home') }}">9bnb<span>CONTENT STUDIO</span></a>
            <div class="intro-copy"><p class="eyebrow">YOUR CONTENT WORKSPACE</p><h1>Every property.<br>A clearer story.</h1><p>Follow your properties, review fresh drafts and keep your content up to date in one private workspace.</p></div>
            <div class="publishing"><span aria-hidden="true"></span>Website publishing remains off.</div>
        </section>
        <section class="auth-card" aria-label="Account access">
            @yield('form')
            <p class="private-note">Private access for your 9bnb content team.</p>
        </section>
    </main>
</body>
</html>
