<?php

namespace App\Domain\PropertyIntelligence\LocationResolution;

interface ResolvePropertyLocation
{
    public function handle(PropertyLocationHints $hints): ResolvedPropertyLocation;
}