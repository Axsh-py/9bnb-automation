<?php

use App\Http\Controllers\ContentAutomationController;
use App\Http\Controllers\ContentStudioController;
use App\Http\Controllers\ContentStudioSessionController;
use App\Http\Controllers\DemoJournalController;
use App\Http\Controllers\PropertyArticleController;
use App\Http\Controllers\TimelyResearchController;
use App\Http\Middleware\ContentStudioSecurityHeaders;
use App\Http\Middleware\RequireContentStudioGrant;
use App\Http\Middleware\RequireContentStudioSession;
use App\Http\Middleware\RequireExpiringContentPreview;
use Illuminate\Support\Facades\Route;

Route::middleware(ContentStudioSecurityHeaders::class)->group(function () {
    Route::get('/', [ContentStudioSessionController::class, 'home'])->name('studio.home');
    Route::get('/login', [ContentStudioSessionController::class, 'create'])->name('login');
    Route::post('/login', [ContentStudioSessionController::class, 'store'])->middleware('throttle:20,1')->name('studio.login');
    Route::post('/logout', [ContentStudioSessionController::class, 'destroy'])->middleware('throttle:20,1')->name('studio.logout');
    Route::get('/setup/{token}', [ContentStudioSessionController::class, 'setup'])->where('token', '[a-f0-9]{64}')->middleware('throttle:20,1')->name('studio.setup');
    Route::post('/setup/{token}', [ContentStudioSessionController::class, 'activate'])->where('token', '[a-f0-9]{64}')->middleware('throttle:10,1')->name('studio.activate');

    Route::prefix('content-studio')->middleware([RequireContentStudioSession::class, 'throttle:studio'])->group(function () {
        Route::get('/dashboard', [ContentAutomationController::class, 'dashboard'])->name('studio.dashboard');
        Route::get('/articles', [PropertyArticleController::class, 'index'])->name('studio.articles');
        Route::get('/events', [TimelyResearchController::class, 'index'])->name('studio.events');
        Route::get('/demo', [DemoJournalController::class, 'index'])->name('studio.demo');
        Route::get('/demo/updates', [DemoJournalController::class, 'updates'])->name('studio.demo.updates');
        Route::get('/demo/stories/{property}', [DemoJournalController::class, 'show'])->whereUuid('property')->name('studio.demo.story');
        Route::get('/demo/articles/{draft}', [DemoJournalController::class, 'article'])->whereNumber('draft')->name('studio.demo.article');
        Route::get('/demo/archive/{kind}/{id}', [DemoJournalController::class, 'archive'])->whereIn('kind', ['section', 'article', 'edition'])->whereNumber('id')->name('studio.demo.archive');
        Route::get('/website-preview/{draft}', [ContentStudioController::class, 'article'])->whereNumber('draft')->name('studio.article');
        Route::get('/', fn () => redirect()->route('studio.dashboard'));
        Route::get('/data', [ContentAutomationController::class, 'data'])->name('studio.data');
        Route::get('/review-data', [ContentAutomationController::class, 'review'])->name('studio.review');
        Route::get('/properties/{property}', [ContentAutomationController::class, 'detail'])->whereUuid('property')->name('studio.detail');
        Route::post('/properties/{property}/review', [ContentAutomationController::class, 'action'])->whereUuid('property')->name('studio.action');
        Route::post('/properties/{property}/article-options/choose', [ContentAutomationController::class, 'choose'])->whereUuid('property')->name('studio.choose');
        Route::post('/properties/{property}/daily-review', [ContentAutomationController::class, 'dailyReview'])->whereUuid('property')->name('studio.daily-review');
    });
});

Route::prefix('content-studio/automation/{grant}')->whereUuid('grant')
    ->middleware(['signed:relative,page,per_page,version', RequireExpiringContentPreview::class, RequireContentStudioGrant::class, 'throttle:studio-grant'])
    ->group(function () {
        Route::get('/', [ContentAutomationController::class, 'dashboard'])->name('automation.dashboard');
        Route::get('/data', [ContentAutomationController::class, 'data'])->name('automation.data');
        Route::get('/review-data', [ContentAutomationController::class, 'review'])->name('automation.review');
        Route::get('/properties/{property}', [ContentAutomationController::class, 'detail'])->whereUuid('property')->name('automation.detail');
        Route::post('/properties/{property}/review', [ContentAutomationController::class, 'action'])->whereUuid('property')->name('automation.action');
        Route::post('/properties/{property}/article-options/choose', [ContentAutomationController::class, 'choose'])->whereUuid('property')->name('automation.choose');
        Route::post('/properties/{property}/daily-review', [ContentAutomationController::class, 'dailyReview'])->whereUuid('property')->name('automation.daily-review');
    });

Route::middleware(['signed:relative', RequireExpiringContentPreview::class, 'throttle:60,1'])->group(function () {
    Route::get('/content-studio/drafts/{draft}', [ContentStudioController::class, 'show'])->whereNumber('draft')->name('content-studio.show');
    Route::get('/content-studio/drafts/{draft}/download', [ContentStudioController::class, 'download'])->whereNumber('draft')->name('content-studio.download');
    Route::get('/content-studio/drafts/{draft}/article', [ContentStudioController::class, 'article'])->whereNumber('draft')->name('content-studio.article');
});
