<?php

namespace App\Http\Controllers\Api;

use App\Domain\PropertyIntelligence\IngestVerifiedProperty;
use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionDeferred;
use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionFailed;
use App\Domain\PropertyIntelligence\PropertyIngestionConflict;
use App\Http\Controllers\Controller;
use App\Http\Requests\IngestPropertyRequest;
use Illuminate\Http\JsonResponse;
use InvalidArgumentException;
use Symfony\Component\HttpFoundation\Response;

final class IngestPropertyController extends Controller
{
    public function __invoke(
        IngestPropertyRequest $request,
        IngestVerifiedProperty $ingestProperty,
    ): JsonResponse {
        $validated = $request->validated();

        try {
            $result = $ingestProperty->handle(
                $validated['location'],
                $validated['property'],
            );
        } catch (PropertyIngestionConflict $exception) {
            return response()->json([
                'message' => $exception->getMessage(),
            ], Response::HTTP_CONFLICT);
        } catch (LocationResolutionDeferred $exception) {
            $retryAfter = max(1, $exception->retryAfterSeconds);

            return response()
                ->json([
                    'message' => 'Property location verification is temporarily unavailable.',
                    'code' => 'location_resolution_deferred',
                    'reason' => $exception->reason,
                    'retry_after_seconds' => $retryAfter,
                ], Response::HTTP_SERVICE_UNAVAILABLE)
                ->header('Retry-After', (string) $retryAfter);
        } catch (LocationResolutionFailed $exception) {
            return response()->json([
                'message' => 'Property location could not be verified.',
                'code' => 'location_resolution_failed',
                'reason' => $exception->reason,
            ], Response::HTTP_UNPROCESSABLE_ENTITY);
        } catch (InvalidArgumentException $exception) {
            return response()->json([
                'message' => $exception->getMessage(),
            ], Response::HTTP_UNPROCESSABLE_ENTITY);
        }

        $snapshot = $result['snapshot'];
        $destination = $result['destination'];
        $researchState = $result['research_state'];

        return response()->json([
            'data' => [
                'ingestion_status' => $result['status'],
                'destination' => [
                    'public_id' => $destination->public_id,
                    'canonical_key' => $destination->canonical_key,
                    'status' => $destination->status,
                ],
                'property_snapshot' => [
                    'public_id' => $snapshot->public_id,
                    'source_system' => $snapshot->source_system,
                    'source_property_id' => $snapshot->source_property_id,
                    'is_current' => $snapshot->is_current,
                    'source_updated_at' => $snapshot->source_updated_at?->toIso8601String(),
                ],
                'destination_research' => [
                    'status' => $researchState->status,
                ],
            ],
        ], $result['status'] === 'created'
            ? Response::HTTP_CREATED
            : Response::HTTP_OK);
    }
}