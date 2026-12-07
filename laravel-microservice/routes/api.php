<?php

use App\Http\Controllers\Api\ImportContentInventoryController;
use App\Http\Controllers\Api\IngestPropertyController;
use App\Http\Controllers\ContentAutomationController;
use App\Http\Middleware\AuthenticateContentAutomation;
use App\Http\Middleware\AuthenticatePropertyIngestion;
use Illuminate\Support\Facades\Route;

Route::prefix('v1/content-automation')->middleware([AuthenticateContentAutomation::class, 'throttle:60,1'])->group(function () {
    Route::get('/properties', [ContentAutomationController::class, 'index']);
    Route::get('/properties/{property}', [ContentAutomationController::class, 'detail'])->whereUuid('property');
});

Route::post('/v1/property-snapshots', IngestPropertyController::class)
    ->middleware(AuthenticatePropertyIngestion::class)
    ->name('property-ingestion.store');

// Same authenticated first-party connector; reads/imports inventory, never writes CMS content.
Route::post('/v1/destinations/{destination}/content-inventory', ImportContentInventoryController::class)
    ->whereUuid('destination')->middleware([AuthenticatePropertyIngestion::class, 'throttle:30,1'])
    ->name('content-inventory.store');
