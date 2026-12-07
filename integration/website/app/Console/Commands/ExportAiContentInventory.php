<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use RuntimeException;

class ExportAiContentInventory extends Command
{
    protected $signature = 'ai-content:export-content-inventory {city} {region} {country_code}';
    protected $description = 'Export complete all-status destination content inventory; fail closed on unmapped travel content';

    public function handle()
    {
        $scope = ['city' => $this->argument('city'), 'region' => $this->argument('region'), 'country_code' => strtoupper($this->argument('country_code'))];
        try {
            // A consistent all-locale scan includes drafts/rejected/published rows.
            DB::statement('SET TRANSACTION ISOLATION LEVEL REPEATABLE READ');
            $export = DB::transaction(function () use ($scope) {
                $observedAt = now()->utc()->toIso8601String();
                $items = [];
                $counts = [];
                $blogs = DB::table('blog_posts')->orderBy('id')->limit(10001)->get();
                $pages = DB::table('custom_pages')->orderBy('id')->limit(10001)->get();
                $counts['blog_posts'] = $blogs->count();
                $counts['custom_pages'] = $pages->count();
                $counts['help_articles'] = DB::table('help_articles')->count();
                if ($blogs->count() > 10000 || $pages->count() > 10000 || $counts['help_articles'] > 0) {
                    throw new RuntimeException('Inventory exceeds supported complete-scan bounds or contains unmapped help articles.');
                }
                $contexts = DB::table('location_research_contexts')->whereIn('id', $blogs->pluck('location_research_context_id')->filter()->unique())->get()->keyBy('id');
                foreach ($blogs as $blog) {
                    $context = $contexts->get($blog->location_research_context_id);
                    if ($context === null || ! $context->country_code || ! $context->city) {
                        throw new RuntimeException('Unmapped blog content prevents authoritative destination absence.');
                    }
                    if (! $this->matches((array) $context, $scope)) continue;
                    $items[] = ['external_content_id' => 'blog:'.$blog->id, 'content_type' => 'article',
                        'title' => $blog->title, 'canonical_url' => 'https://9bnb.com/blog/'.rawurlencode($blog->slug),
                        'locale' => null, 'publication_status' => $blog->published ? 'published' : 'draft',
                        'source_updated_at' => $blog->updated_at];
                }
                foreach ($pages as $page) {
                    // The site's legal pages are global policies, not destination surfaces.
                    if ($page->category === 'legal') continue;
                    $meta = json_decode($page->meta ?? '{}', true);
                    $destination = $meta['destination'] ?? null;
                    $type = $meta['content_type'] ?? null;
                    if (! is_array($destination) || ! in_array($type, ['destination_guide','destination_page','faq'], true)) {
                        throw new RuntimeException('Unmapped non-legal page prevents authoritative destination absence.');
                    }
                    if (! $this->matches($destination, $scope)) continue;
                    $items[] = ['external_content_id' => 'page:'.$page->id, 'content_type' => $type, 'title' => $page->title,
                        'canonical_url' => null, 'locale' => $meta['locale'] ?? null,
                        'publication_status' => $page->published ? 'published' : 'draft', 'source_updated_at' => $page->updated_at];
                }
                return ['schema' => '9bnb-content-inventory-v1', 'source_system' => '9bnb_main_website',
                    'source_version' => (string) Str::uuid(), 'observed_at' => $observedAt, 'scope' => $scope,
                    'complete' => true, 'all_locales' => true, 'scanned_counts' => $counts, 'item_count' => count($items), 'items' => $items];
            });
            $this->line(json_encode($export, JSON_THROW_ON_ERROR|JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES));
            return 0;
        } catch (RuntimeException) {
            $this->error('Complete inventory export unavailable. Check destination mappings, database availability and complete-scan bounds.');
            return 1;
        }
    }

    private function matches(array $context, array $scope): bool
    {
        $normalize = static function ($value) { return Str::lower(Str::ascii(trim((string) $value))); };
        foreach (['country_code','city','region'] as $key) {
            if (! isset($context[$key]) || trim((string) $context[$key]) === '') {
                throw new RuntimeException('Destination identity is incomplete in a content location mapping.');
            }
            if ($normalize($context[$key]) !== $normalize($scope[$key])) return false;
        }
        return true;
    }
}
