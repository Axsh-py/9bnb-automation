@extends('content-studio.auth-layout')
@section('title', 'Sign in')
@section('form')
    <p class="eyebrow">WELCOME BACK</p>
    <h2>Sign in to Content Studio</h2>
    <p class="description">Your properties and latest drafts are ready when you are.</p>
    @if(session('status'))<p class="status" role="status">{{ session('status') }}</p>@endif
    @if($errors->any())<p class="error" role="alert">{{ $errors->first() }}</p>@endif
    <form method="post" action="{{ route('studio.login') }}">
        @csrf
        <label for="email">Email address</label>
        <input id="email" type="email" name="email" value="{{ old('email') }}" autocomplete="username" maxlength="254" required autofocus>
        <label for="password">Password</label>
        <input id="password" type="password" name="password" autocomplete="current-password" maxlength="72" required>
        <button type="submit">Sign in</button>
    </form>
    <p class="help">First time here? Use your account setup invitation to choose your password. If you need access or a password reset, contact your workspace operator.</p>
@endsection
