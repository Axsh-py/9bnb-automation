<?php

namespace App\Domain\ContentGeneration;

use App\Models\ContentGenerationPolicy;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

final class RecordContentGenerationPolicy
{
    public function handle(array $policy): ContentGenerationPolicy
    {
        $normalized = $this->normalize($policy);
        $json = json_encode($normalized, JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
        $fingerprint = hash('sha256', $json);

        return DB::transaction(function () use ($normalized, $fingerprint) {
            $row = ContentGenerationPolicy::firstOrCreate(
                ['fingerprint' => $fingerprint],
                [
                    'version' => (string) ($normalized['version'] ?? ''),
                    'provider' => (string) ($normalized['provider'] ?? ''),
                    'model_name' => (string) ($normalized['model'] ?? ''),
                    'create_locale' => $normalized['create_locale'] ?? null,
                    'policy' => $normalized,
                    'created_at' => CarbonImmutable::now(),
                ],
            );
            $current = DB::table('content_generation_policy_state')->where('singleton', true)->value('policy_id');
            if ((int) $current !== (int) $row->id) {
                if ($current === null) {
                    DB::table('content_generation_policy_state')->insert(['singleton' => true, 'policy_id' => $row->id, 'activated_at' => CarbonImmutable::now()]);
                } else {
                    DB::table('content_generation_policy_state')->where('singleton', true)->update(['policy_id' => $row->id, 'activated_at' => CarbonImmutable::now()]);
                }
            }

            return $row->fresh();
        }, 3);
    }

    private function normalize(mixed $value): mixed
    {
        if (! is_array($value)) {
            return $value;
        }
        foreach ($value as $key => $item) {
            $value[$key] = $this->normalize($item);
        }
        if (! array_is_list($value)) {
            ksort($value);
        }
        return $value;
    }
}
