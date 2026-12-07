<?php

namespace App\Domain\DestinationIntelligence;

use Illuminate\Support\Str;
use LogicException;

/**
 * Normalizes Mexican state (region) names against the reviewed mapping in
 * config/mexico_regions.php. Unknown or ambiguous values are never guessed
 * into a state.
 */
final class MexicanRegions
{
    /** @var array<string, array{name: string, evidence_terms: list<string>}> */
    private array $states = [];

    /** @var array<string, string> normalized spelling => state key */
    private array $lookup = [];

    /**
     * @param  array<string, array{name: string, aliases?: list<string>, input_aliases?: list<string>}>|null  $states
     */
    public function __construct(?array $states = null)
    {
        $states ??= (array) config('mexico_regions.states', []);

        foreach ($states as $key => $state) {
            $name = (string) ($state['name'] ?? '');
            $evidenceTerms = [];

            foreach ([$name, (string) $key, ...($state['aliases'] ?? [])] as $index => $spelling) {
                $normalized = $this->register((string) $key, (string) $spelling);

                // The configuration key is an identifier, not a reviewed spelling for source text.
                if ($index !== 1) {
                    $evidenceTerms[$normalized] = $normalized;
                }
            }

            foreach ($state['input_aliases'] ?? [] as $spelling) {
                $this->register((string) $key, (string) $spelling);
            }

            $this->states[(string) $key] = ['name' => $name, 'evidence_terms' => array_values($evidenceTerms)];
        }
    }

    /**
     * Lower-case ASCII text with punctuation and repeated whitespace collapsed to single spaces.
     */
    public static function normalize(?string $value): string
    {
        return trim((string) preg_replace('/[^a-z0-9]+/', ' ', Str::lower(Str::ascii(trim((string) $value)))));
    }

    /**
     * The reviewed state key for a value, or null when it is empty, unknown or ambiguous.
     */
    public function key(?string $value): ?string
    {
        return $this->lookup[self::normalize($value)] ?? null;
    }

    /**
     * The canonical display name for a value, or null when it is not a reviewed state spelling.
     */
    public function canonicalName(?string $value): ?string
    {
        $key = $this->key($value);

        return $key === null ? null : $this->states[$key]['name'];
    }

    /**
     * Whether two non-empty regions name the same place. Reviewed states compare by
     * state; other stored values fall back to case/accent/punctuation-insensitive text.
     */
    public function same(string $left, string $right): bool
    {
        $leftKey = $this->key($left);
        $rightKey = $this->key($right);

        if ($leftKey !== null || $rightKey !== null) {
            return $leftKey === $rightKey;
        }

        $left = self::normalize($left);

        return $left !== '' && $left === self::normalize($right);
    }

    /**
     * Whether the text names the given region as a whole term. Mentions of a
     * different state whose name contains this one (e.g. "Baja California Sur"
     * for "Baja California") never count. An empty region is never mentioned.
     */
    public function mentionedIn(string $text, ?string $region): bool
    {
        $key = $this->key($region);
        $terms = $key === null
            ? array_filter([self::normalize($region)])
            : $this->states[$key]['evidence_terms'];

        if ($terms === []) {
            return false;
        }

        $text = ' '.self::normalize($text).' ';

        foreach ($this->states as $otherKey => $other) {
            if ($otherKey === $key) {
                continue;
            }

            foreach ($other['evidence_terms'] as $otherTerm) {
                foreach ($terms as $term) {
                    if ($otherTerm !== $term && str_contains(' '.$otherTerm.' ', ' '.$term.' ')) {
                        $text = (string) preg_replace('/(?<= )'.preg_quote($otherTerm, '/').'(?= )/', '|', $text);
                    }
                }
            }
        }

        foreach ($terms as $term) {
            if (preg_match('/(?<= )'.preg_quote($term, '/').'(?= )/', $text) === 1) {
                return true;
            }
        }

        return false;
    }

    private function register(string $key, string $spelling): string
    {
        $normalized = self::normalize($spelling);

        if ($normalized === '' || $normalized === 'mexico') {
            throw new LogicException("Reviewed Mexican region spelling [{$spelling}] is empty or ambiguous.");
        }

        if (isset($this->lookup[$normalized]) && $this->lookup[$normalized] !== $key) {
            throw new LogicException("Reviewed Mexican region spelling [{$spelling}] maps to more than one state.");
        }

        $this->lookup[$normalized] = $key;

        return $normalized;
    }
}
