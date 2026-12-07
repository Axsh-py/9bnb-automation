<?php

namespace App\Http\Controllers\Api;

use App\Domain\ContentOpportunity\ImportWebsiteContentInventory;
use App\Http\Controllers\Controller;
use App\Models\Destination;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use InvalidArgumentException;

final class ImportContentInventoryController extends Controller
{
    public function __invoke(Request $request, string $destination, ImportWebsiteContentInventory $import): JsonResponse
    {
        $destinationId = Destination::where('public_id', $destination)->firstOrFail()->id;
        try {
            $snapshot = $import->handle($destinationId, $request->json()->all());
        } catch (InvalidArgumentException) {
            return response()->json(['message' => 'A fresh, complete inventory for this destination is required.'], 422);
        }

        return response()->json(['data' => ['snapshot_id' => $snapshot->id, 'status' => $snapshot->status,
            'item_count' => $snapshot->item_count, 'valid_until' => $snapshot->valid_until->toIso8601String()]]);
    }
}
