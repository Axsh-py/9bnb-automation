<?php

namespace App\Domain\SeoContentPlanning;

interface PlanSeoContent
{
    public function handle(PlanningInput $input): array;
}
