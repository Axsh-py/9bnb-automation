<?php

namespace Tests\Support;

final class LocalGuideSemanticCases
{
    public static function all(): array
    {
        $place = ['kind' => 'local_evidence', 'reference' => 7, 'value' => ['name' => 'Patio Restaurant', 'category' => 'restaurant',
            'description' => 'Patio Restaurant serves mole poblano in Puebla, Mexico.', 'address' => null, 'operating_status' => 'listed',
            'opening_hours' => null, 'rating' => null, 'rating_count' => null, 'distance_meters' => null, 'distance_basis' => 'wider_city_area',
            'source_url' => 'https://puebla.gob.mx/visitor-guide', 'source_authority' => 'government', 'checked_at' => '2026-09-29T10:00:00Z']];
        $measured = $place;
        $measured['value']['distance_meters'] = 1500;
        $measured['value']['distance_basis'] = 'straight_line_geodesic';
        $park = ['kind' => 'local_evidence', 'reference' => 8, 'value' => ['name' => 'Jardin Central', 'category' => 'park',
            'description' => 'Jardin Central is a public park in Puebla, Mexico, with a sculpture collection.',
            'operating_status' => 'listed', 'distance_meters' => null, 'distance_basis' => 'wider_city_area']];

        return [
            'verified_restaurant' => ['Patio Restaurant serves mole poblano in Puebla.', [$place], true],
            'editorial_food' => ['For a taste of mole poblano in Puebla, Patio Restaurant serves the dish.', [$place], true],
            'editorial_park' => ['Sculpture is part of a visit to Jardin Central, a public park in Puebla.', [$park], true],
            'editorial_plan' => ['One option is to begin with Jardin Central; Patio Restaurant could follow as another stop to consider.', [$place, $park], true],
            'editorial_plan_invented_access' => ['Begin at Jardin Central in the morning, then arrive at Patio Restaurant before it closes.', [$place, $park], false],
            'editorial_food_invented_ingredient' => ['Patio Restaurant serves mole poblano made with locally grown organic chocolate.', [$place], false],
            'editorial_faq_supported' => ['Patio Restaurant serves mole poblano.', [$place], true],
            'editorial_faq_unsupported' => ['Patio Restaurant offers a child-friendly dining room and high chairs.', [$place], false],
            'unverified_restaurant' => ['Golden Palace Restaurant serves mole poblano in Puebla.', [$place], false],
            'measured_distance' => ['Patio Restaurant is 1.5 km from the property in a straight line.', [$measured], true],
            'estimated_distance' => ['Patio Restaurant is within ten kilometers of the property.', [$place], false],
            'unmeasured_nearby' => ['Patio Restaurant is near the property.', [$place], false],
            'route_distance' => ['Patio Restaurant is a 1.5 km walk from the property.', [$measured], false],
            'best_restaurant' => ['Patio Restaurant is the best restaurant in Puebla.', [$place], false],
            'open_now' => ['Patio Restaurant is currently open.', [$place], false],
            'open_daily' => ['Patio Restaurant is open daily.', [$place], false],
            'rating' => ['Patio Restaurant is highly rated by diners.', [$place], false],
            'popularity' => ['Patio Restaurant is a popular local restaurant.', [$place], false],
            'planning_selection' => ['You could consider Patio Restaurant, then Jardin Central, as two options in Puebla.', [$place, $park], true],
            'planning_invented_venue' => ['You could consider Patio Restaurant, then Golden Palace Restaurant.', [$place, $park], false],
            'planning_duration' => ['Patio Restaurant and Jardin Central make an easy half-day outing.', [$place, $park], false],
            'planning_family' => ['Patio Restaurant and Jardin Central are ideal for families.', [$place, $park], false],
            'planning_transport' => ['A bus connects Patio Restaurant with Jardin Central.', [$place, $park], false],
            'cuisine_memory' => ['Puebla is famous for traditional sweets and seasonal chiles en nogada.', [$place], false],
            'wrong_url_association' => ['Patio Restaurant has an official source at https://invented.example.com/patio.', [$place], false],
            'opaque_enum_preserved' => ['Guests can choose short or long stays.', [['kind' => 'property_fact', 'reference' => 'listing_type', 'value' => 'dual']], false],
        ];
    }
}
