@extends('content-studio.auth-layout')
@section('title', 'Set up your account')
@section('form')
    <p class="eyebrow">LET’S GET YOU STARTED</p>
    <h2>Create your workspace account</h2>
    <p class="description">Set this up once. Next time, open the main URL and sign in.</p>
    @if($errors->any())<p class="error" role="alert">{{ $errors->first() }}</p>@endif
    <form method="post" action="{{ route('studio.activate', ['token' => request()->route('token')]) }}">
        @csrf
        <label for="name">Your name</label>
        <input id="name" name="name" value="{{ old('name') }}" autocomplete="name" maxlength="80" required autofocus>
        <label for="email">Email address</label>
        <input id="email" type="email" name="email" value="{{ $invitation->email ?? old('email') }}" autocomplete="username" maxlength="254" required @readonly($invitation->email !== null)>
        <label for="password">Choose a password</label>
        <input id="password" type="password" name="password" autocomplete="new-password" minlength="12" maxlength="72" aria-describedby="password-help" required>
        <p id="password-help" class="field-help">At least 12 characters, including letters and numbers.</p>
        <label for="password_confirmation">Confirm password</label>
        <input id="password_confirmation" type="password" name="password_confirmation" autocomplete="new-password" minlength="12" maxlength="72" required>
        <button type="submit">Create account &amp; open dashboard</button>
    </form>
    <p class="help">Already have an account? <a href="{{ route('login') }}">Sign in</a></p>
@endsection
