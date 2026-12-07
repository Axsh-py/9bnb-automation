<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

final class IngestPropertyRequest extends FormRequest
{
    public function authorize(): bool
    {
        // Authentication is enforced by AuthenticatePropertyIngestion before
        // this request reaches the controller.
        return true;
    }

    public function rules(): array
    {
        return [
            // Legacy caller-owned destination identity is not accepted by the
            // public verified-ingestion contract.
            'destination' => ['prohibited'],
            'source_system' => ['prohibited'],

            'location' => [
                'required',
                'array:city,postal_code,latitude,longitude,source_fingerprint,source_scope,source_locality,source_region',
            ],
            'location.city' => [
                'required',
                'string',
                'max:255',
            ],
            'location.postal_code' => [
                'nullable',
                'string',
                'regex:/^\d{5}$/D',
            ],
            'location.latitude' => [
                'nullable',
                'required_with:location.longitude',
                'numeric',
                'between:-90,90',
            ],
            'location.longitude' => [
                'nullable',
                'required_with:location.latitude',
                'numeric',
                'between:-180,180',
            ],

            'location.source_fingerprint' => [
                'nullable',
                'string',
                'regex:/^[0-9a-f]{64}$/D',
            ],
            'location.source_scope' => [
                'nullable',
                'string',
                'in:city,locality',
            ],
            'location.source_locality' => [
                'nullable',
                'string',
                'max:120',
            ],
            'location.source_region' => [
                'nullable',
                'string',
                'max:255',
            ],

            'property' => [
                'required',
                'array:source_property_id,source_property_slug,source_property_url,title,description,property_type,listing_type,property_status,address,bedrooms,bathrooms,guest_capacity,currency,nightly_price,amenities,features,images,source_updated_at',
            ],

            // The server owns source-system and verified geography.
            'property.source_system' => ['prohibited'],
            'property.city' => ['prohibited'],
            'property.region' => ['prohibited'],
            'property.country' => ['prohibited'],
            'property.country_code' => ['prohibited'],
            'property.latitude' => ['prohibited'],
            'property.longitude' => ['prohibited'],

            'property.source_property_id' => [
                'required',
                'string',
                'max:191',
            ],
            'property.source_property_slug' => [
                'nullable',
                'string',
                'max:255',
            ],
            'property.source_property_url' => [
                'nullable',
                'string',
                'max:2048',
                'url',
                'starts_with:https://',
            ],
            'property.title' => [
                'required',
                'string',
                'max:255',
            ],
            'property.description' => [
                'nullable',
                'string',
                'max:50000',
            ],
            'property.property_type' => [
                'nullable',
                'string',
                'max:100',
            ],
            'property.listing_type' => [
                'nullable',
                'string',
                'max:50',
            ],
            'property.property_status' => [
                'nullable',
                'string',
                'max:50',
            ],
            'property.address' => [
                'nullable',
                'string',
                'max:1000',
            ],
            'property.bedrooms' => [
                'nullable',
                'integer',
                'between:0,65535',
            ],
            'property.bathrooms' => [
                'nullable',
                'numeric',
                'between:0,999.9',
            ],
            'property.guest_capacity' => [
                'nullable',
                'integer',
                'between:0,65535',
            ],
            'property.currency' => [
                'nullable',
                'string',
                'size:3',
                'regex:/^[A-Z]{3}$/D',
            ],
            'property.nightly_price' => [
                'nullable',
                'numeric',
                'min:0',
                'max:999999999999.99',
            ],
            'property.amenities' => [
                'nullable',
                'array',
                'max:100',
            ],
            'property.amenities.*' => [
                'string',
                'max:255',
            ],
            'property.features' => [
                'nullable',
                'array',
                'max:100',
            ],
            'property.features.*' => [
                'string',
                'max:255',
            ],
            'property.images' => [
                'nullable',
                'array',
                'max:100',
            ],
            'property.source_updated_at' => [
                'required',
                'date',
                'regex:/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$/D',
            ],
        ];
    }
}