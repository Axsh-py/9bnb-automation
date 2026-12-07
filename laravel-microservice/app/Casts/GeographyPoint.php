<?php

namespace App\Casts;

use Illuminate\Contracts\Database\Eloquent\CastsAttributes;
use Illuminate\Database\Eloquent\Model;
use LogicException;

class GeographyPoint implements CastsAttributes
{
    /**
     * Cast the given value.
     *
     * @param  array<string, mixed>  $attributes
     */
    public function get(Model $model, string $key, mixed $value, array $attributes): mixed
    {
        if ($value === null || $model->getConnection()->getDriverName() !== 'mysql') {
            return $value;
        }

        if (! is_string($value) || strlen($value) !== 25 || bin2hex(substr($value, 0, 9)) !== 'e61000000101000000') {
            throw new LogicException('Unexpected WGS84 point encoding.');
        }

        return '0101000020E6100000'.strtoupper(bin2hex(substr($value, 9)));
    }

    /**
     * Prepare the given value for storage.
     *
     * @param  array<string, mixed>  $attributes
     */
    public function set(Model $model, string $key, mixed $value, array $attributes): mixed
    {
        throw new LogicException('Location is derived from latitude and longitude.');
    }
}
