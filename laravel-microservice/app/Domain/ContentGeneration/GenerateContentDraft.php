<?php

namespace App\Domain\ContentGeneration;

interface GenerateContentDraft
{
    public function handle(GenerationInput $input): array;
}
