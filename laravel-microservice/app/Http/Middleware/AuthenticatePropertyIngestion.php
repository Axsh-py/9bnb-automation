<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

final class AuthenticatePropertyIngestion
{
    public function handle(Request $request, Closure $next): Response
    {
        if (config('property_ingestion.enabled') !== true) {
            return response()->json([
                'message' => 'Property ingestion is unavailable.',
            ], Response::HTTP_SERVICE_UNAVAILABLE);
        }

        $configuredToken = trim((string) config('property_ingestion.token', ''));

        if ($configuredToken === '') {
            return response()->json([
                'message' => 'Property ingestion is unavailable.',
            ], Response::HTTP_SERVICE_UNAVAILABLE);
        }

        $maximumBytes = max(1024, (int) config('property_ingestion.max_body_bytes', 1048576));

        if (strlen($request->getContent()) > $maximumBytes) {
            return response()->json([
                'message' => 'Request payload is too large.',
            ], Response::HTTP_REQUEST_ENTITY_TOO_LARGE);
        }

        $providedToken = trim((string) ($request->bearerToken() ?? ''));

        if ($providedToken === '' || ! hash_equals($configuredToken, $providedToken)) {
            return response()->json([
                'message' => 'Unauthenticated.',
            ], Response::HTTP_UNAUTHORIZED);
        }

        return $next($request);
    }
}
