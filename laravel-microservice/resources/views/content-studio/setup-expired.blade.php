@extends('content-studio.auth-layout')
@section('title', 'Account setup')
@section('form')
    <p class="eyebrow">ACCOUNT ACCESS</p>
    <h2>This setup link is no longer available</h2>
    <p class="description">If you have already created your account, sign in using your email and password. Otherwise, ask your workspace operator for a fresh invitation.</p>
    <a class="button" href="{{ route('login') }}">Go to sign in</a>
@endsection
