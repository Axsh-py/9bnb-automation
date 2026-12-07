<?php

namespace App\Infrastructure\GooglePlaces;

use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionDeferred;
use App\Domain\PropertyIntelligence\LocationResolution\LocationResolutionFailed;
use App\Domain\PropertyIntelligence\LocationResolution\PropertyLocationHints;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvedPropertyLocation;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvePropertyLocation;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use JsonException;
use Throwable;

final class GooglePlacesLocationResolver implements ResolvePropertyLocation
{
    public const ENDPOINT = 'https://places.googleapis.com/v1/places:searchText';

    private const FIELD_MASK =
        'places.id,places.addressComponents,places.location,places.types';

    private const MAX_RESPONSE_BYTES = 262144;

    public function handle(PropertyLocationHints $hints): ResolvedPropertyLocation
    {
        if (! config('google_places.enabled', false)) {
            throw new LocationResolutionDeferred('provider_disabled', 3600);
        }

        $key = config('google_places.api_key');

        if (! is_string($key) || trim($key) === '') {
            throw new LocationResolutionDeferred('provider_unavailable', 3600);
        }

        if (preg_match('/[\x00-\x20\x7f]/', $key)) {
            throw new LocationResolutionFailed('provider_configuration');
        }

        $limit = max(
            1,
            min(5, (int) config('google_places.candidate_limit', 5))
        );

        $query = $hints->city;

        if ($hints->postalCode !== null) {
            $query .= ' '.$hints->postalCode;
        }

        $query .= ' Mexico';

        $payload = [
            'textQuery' => $query,
            'regionCode' => 'MX',
            'pageSize' => $limit,
        ];

        if ($hints->latitude !== null && $hints->longitude !== null) {
            $payload['locationBias'] = [
                'circle' => [
                    'center' => [
                        'latitude' => $hints->latitude,
                        'longitude' => $hints->longitude,
                    ],
                    'radius' => 50000.0,
                ],
            ];
        }

        try {
            $response = Http::acceptJson()
                ->asJson()
                ->withHeaders([
                    'X-Goog-Api-Key' => $key,
                    'X-Goog-FieldMask' => self::FIELD_MASK,
                ])
                ->connectTimeout(max(
                    1,
                    min(10, (int) config('google_places.connect_timeout', 5))
                ))
                ->timeout(max(
                    1,
                    min(30, (int) config('google_places.timeout', 15))
                ))
                ->withOptions([
                    'allow_redirects' => false,
                    'verify' => true,
                ])
                ->post(self::ENDPOINT, $payload);

            if ($response->status() === 429) {
                $retryAfter = $response->header('Retry-After');

                $delay = is_string($retryAfter)
                    && preg_match('/^\d{1,9}$/D', $retryAfter)
                        ? max(60, min(86400, (int) $retryAfter))
                        : 3600;

                throw new LocationResolutionDeferred(
                    'provider_rate_limited',
                    $delay,
                );
            }

            if (in_array($response->status(), [401, 403], true)) {
                throw new LocationResolutionDeferred(
                    'provider_authentication',
                    86400,
                );
            }

            if ($response->status() === 408) {
                throw new LocationResolutionDeferred(
                    'provider_timeout',
                    300,
                );
            }

            if ($response->serverError()) {
                throw new LocationResolutionDeferred(
                    'provider_upstream_unavailable',
                    300,
                );
            }

            if ($response->redirect()) {
                throw new LocationResolutionFailed(
                    'provider_redirect_rejected'
                );
            }

            if ($response->status() !== 200) {
                throw new LocationResolutionFailed(
                    'provider_request_rejected'
                );
            }

            $body = $response->body();

            if (strlen($body) > self::MAX_RESPONSE_BYTES) {
                throw new LocationResolutionFailed(
                    'provider_response_too_large'
                );
            }

            if (str_contains($body, $key)) {
                throw new LocationResolutionFailed(
                    'provider_sensitive_response'
                );
            }

            $data = json_decode(
                $body,
                true,
                32,
                JSON_THROW_ON_ERROR,
            );

            if (! is_array($data)) {
                throw new LocationResolutionFailed(
                    'provider_malformed_response'
                );
            }

            $places = $data['places'] ?? [];

            if (! is_array($places)) {
                throw new LocationResolutionFailed(
                    'provider_malformed_response'
                );
            }
            $verified = [];

            foreach ($places as $place) {
                if (! is_array($place)) {
                    continue;
                }

                $resolved = $this->verifiedCandidate($place, $hints);

                if ($resolved !== null) {
                    // Deduplicate by the durable provider identity.
                    $verified[$resolved->externalPlaceId] = $resolved;
                }
            }

            if (count($verified) === 1) {
                return array_values($verified)[0];
            }

            if (count($verified) > 1) {
                throw new LocationResolutionFailed('ambiguous_match');
            }

            throw new LocationResolutionFailed('no_verified_match');
        } catch (ConnectionException) {
            throw new LocationResolutionDeferred(
                'provider_connection_unavailable',
                300,
            );
        } catch (JsonException) {
            throw new LocationResolutionFailed(
                'provider_malformed_response'
            );
        } catch (LocationResolutionDeferred|LocationResolutionFailed $reason) {
            throw $reason;
        } catch (Throwable) {
            // Never retain provider exceptions that could include credentials.
            throw new LocationResolutionFailed('provider_transport_failed');
        }
    }

    private function verifiedCandidate(
        array $place,
        PropertyLocationHints $hints,
    ): ?ResolvedPropertyLocation {
        $id = $place['id'] ?? null;
        $types = $place['types'] ?? null;
        $components = $place['addressComponents'] ?? null;

        if (
            ! is_string($id)
            || trim($id) === ''
            || ! is_array($types)
            || ! is_array($components)
        ) {
            return null;
        }

        $geographyTypes = [
            'locality',
            'postal_town',
            'administrative_area_level_2',
            'administrative_area_level_3',
        ];

        $candidateType = null;

        foreach ($geographyTypes as $type) {
            if (in_array($type, $types, true)) {
                $candidateType = $type;
                break;
            }
        }

        // Never accept a business/POI merely because its address is in the city.
        if ($candidateType === null) {
            return null;
        }

        $countryCode = $this->component(
            $components,
            'country',
            'shortText',
        );

        if ($countryCode === null || strtoupper($countryCode) !== 'MX') {
            return null;
        }

        $candidateName = $this->component(
            $components,
            $candidateType,
            'longText',
        );

        if (
            $candidateName === null
            || ! $this->samePlaceName($candidateName, $hints->city)
        ) {
            return null;
        }

        if ($hints->postalCode !== null) {
            $candidatePostalCode = $this->component(
                $components,
                'postal_code',
                'longText',
            );

            if (
                $candidatePostalCode !== null
                && trim($candidatePostalCode) !== $hints->postalCode
            ) {
                return null;
            }
        }

        $region = $this->component(
            $components,
            'administrative_area_level_1',
            'longText',
        );

        $latitude = null;
        $longitude = null;

        if (
            isset($place['location'])
            && is_array($place['location'])
            && isset(
                $place['location']['latitude'],
                $place['location']['longitude'],
            )
            && is_numeric($place['location']['latitude'])
            && is_numeric($place['location']['longitude'])
        ) {
            $latitude = (float) $place['location']['latitude'];
            $longitude = (float) $place['location']['longitude'];
        }

        return new ResolvedPropertyLocation(
            provider: 'google_places',
            externalPlaceId: trim($id),
            city: trim($candidateName),
            region: $region,
            countryCode: 'MX',
            latitude: $latitude,
            longitude: $longitude,
        );
    }

    private function component(
        array $components,
        string $type,
        string $field,
    ): ?string {
        foreach ($components as $component) {
            if (! is_array($component)) {
                continue;
            }

            $types = $component['types'] ?? [];

            if (
                ! is_array($types)
                || ! in_array($type, $types, true)
            ) {
                continue;
            }

            $value = $component[$field] ?? null;

            if (is_string($value) && trim($value) !== '') {
                return trim($value);
            }
        }

        return null;
    }

    private function samePlaceName(string $left, string $right): bool
    {
        $normalize = static fn (string $value): string => preg_replace(
            '/\s+/u',
            ' ',
            mb_strtolower(Str::ascii(trim($value))),
        ) ?? '';

        return $normalize($left) === $normalize($right);
    }
}
