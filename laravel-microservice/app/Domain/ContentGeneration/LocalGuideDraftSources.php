<?php

namespace App\Domain\ContentGeneration;

use App\Domain\LocalContentResearch\PublicWebSourceUrl;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

final class LocalGuideDraftSources
{
    /** Always inspect the selected draft's immutable manifest, never another property's current catalogue. */
    public function forDraft(int $draftId): array
    {
        $json = DB::table('content_drafts as d')->join('content_generation_inputs as i', 'i.attempt_id', '=', 'd.attempt_id')
            ->where('d.id', $draftId)->value('i.payload');
        $input = $json ? json_decode($json, true, 32, JSON_THROW_ON_ERROR) : [];
        $paragraphEvidence = $this->paragraphEvidence($draftId, $input);
        $guide = $input['local_guide'] ?? ['status' => 'not_requested', 'items' => []];
        if (! isset($input['local_guide'])) {
            return ['status' => 'not_requested', 'verified_count' => 0, 'groups' => [], 'checked_at' => null, 'items' => [], 'paragraph_links' => [], 'paragraph_evidence' => $paragraphEvidence, 'quality' => $this->quality([])];
        }
        $items = [];
        $query = DB::table('destination_local_evidence as local')->leftJoin('destination_source_evidence as source', 'source.id', '=', 'local.source_evidence_id')
            ->whereIn('local.id', array_column($guide['items'], 'local_evidence_id'));
        $columns = ['local.id', 'local.evidence_hash', 'local.source_url', 'local.destination_id', 'local.excerpts', 'local.geography_excerpt'];
        if (Schema::hasTable('destination_timely_checks')) {
            $query->leftJoin('destination_timely_checks as timely', 'timely.id', '=', 'local.timely_check_id');
            $columns = [...$columns,
                DB::raw('coalesce(source.source_title,timely.source_title) as source_title'),
                DB::raw('coalesce(source.canonical_url,timely.source_url) as canonical_url'),
                DB::raw("CASE WHEN timely.status='verified' THEN 'fetched' ELSE source.fetch_status END as fetch_status")];
        } else {
            $columns = [...$columns, 'source.source_title', 'source.canonical_url', 'source.fetch_status'];
        }
        $records = $query->get($columns)->keyBy('id');
        foreach ($guide['items'] as $item) {
            try {
                $item['source_url'] = (new PublicWebSourceUrl($item['source_url']))->value;
            } catch (\InvalidArgumentException) {
                continue;
            }
            $row = $records->get($item['local_evidence_id']);
            if ($row === null || $row->evidence_hash !== $item['evidence_hash'] || $row->source_url !== $item['source_url']
                || $row->canonical_url !== $item['source_url'] || $row->destination_id !== $item['destination_id'] || $row->fetch_status !== 'fetched') {
                continue;
            }
            $item['publisher'] = parse_url($item['source_url'], PHP_URL_HOST);
            $item['source_title'] = $row->source_title ?: $item['publisher'];
            $item['source_type'] = match ($item['source_authority']) {
                'official_business' => 'Official venue website', 'government' => 'Government source',
                'official_tourism' => 'Official tourism source', 'authoritative_profile' => 'Listing / profile',
                default => 'Published travel source',
            };
            $item['excerpts'] = json_decode($row->excerpts, true, 16, JSON_THROW_ON_ERROR);
            $item['locate_url'] = mb_stripos(implode(' ', $item['excerpts']), $item['name']) !== false
                ? $item['source_url'].'#:~:text='.str_replace('-', '%2D', rawurlencode($item['name'])) : null;
            $item['geography_excerpt'] = $row->geography_excerpt;
            $item['fresh_now'] = CarbonImmutable::parse($item['checked_at'])->greaterThanOrEqualTo(CarbonImmutable::now()->subDays(7));
            if (isset($item['timely'])) {
                $current = DB::selectOne('SELECT MAX(app_timestamp((app_json_scalar_text(app_json_get(`item`.`value`, \'checked_at\'))))) AS `checked_at` FROM JSON_TABLE(`timely_article_catalogue`(?, app_timestamp(?)), \'$[*]\' COLUMNS (`value` JSON PATH \'$\' NULL ON EMPTY ERROR ON ERROR)) AS `item` WHERE ((((app_json_scalar_text(app_json_get(`item`.`value`, \'identity_key\')) = ?) AND (app_json_scalar_text(app_json_get(`item`.`value`, \'source_url\')) = ?)) AND (app_json_scalar_text(app_json_get(`item`.`value`, \'description\')) = ?)) AND (app_json_get(`item`.`value`, \'timely\') = CAST(? AS JSON)))',
                    [$input['property']['snapshot_id'] ?? DB::table('content_drafts')->where('id', $draftId)->value('property_snapshot_id'),
                        CarbonImmutable::now()->toIso8601String(), $item['identity_key'], $item['source_url'], $item['description'], json_encode($item['timely'], JSON_THROW_ON_ERROR)]);
                $item['fresh_now'] = $current->checked_at !== null;
                $item['rechecked_at'] = $current->checked_at;
            }
            $items[$item['local_evidence_id']] = $item;
        }
        $paragraphs = [];
        foreach (DB::table('content_draft_local_groundings')->where('draft_id', $draftId)->orderBy('local_evidence_id')->get() as $citation) {
            if (isset($items[$citation->local_evidence_id])) {
                $item = $items[$citation->local_evidence_id];
                $group = &$paragraphs[$citation->section_position][$citation->paragraph_position][$item['source_url']];
                $group ??= ['name' => $item['publisher'], 'url' => $item['source_url'], 'source_title' => $item['source_title'],
                    'source_type' => $item['source_type'], 'checked_at' => $item['checked_at'], 'supports' => []];
                $group['checked_at'] = min($group['checked_at'], $item['checked_at']);
                $group['supports'][] = ['local_evidence_id' => $item['local_evidence_id'], 'name' => $item['name'], 'excerpts' => $item['excerpts'], 'locate_url' => $item['locate_url']];
                unset($group);
            }
        }
        foreach ($paragraphs as &$section) {
            foreach ($section as &$links) {
                $links = array_values($links);
            }
            unset($links);
        }
        unset($section);
        $groups = [];
        foreach ($items as $item) {
            $group = match ($item['category']) {
                'restaurant' => 'Restaurants', 'cafe' => 'Cafes', 'medical', 'grocery', 'pharmacy' => 'Medical & essentials',
                'food', 'destination' => 'Food & destination', default => 'Attractions & experiences',
            };
            $groups[$group] = ($groups[$group] ?? 0) + 1;
        }

        return ['status' => $guide['status'], 'verified_count' => count($items), 'source_count' => count(array_unique(array_column($items, 'source_url'))), 'groups' => $groups,
            'checked_at' => $items === [] ? null : min(array_column($items, 'checked_at')),
            'items' => array_values($items), 'paragraph_links' => $paragraphs, 'paragraph_evidence' => $paragraphEvidence, 'quality' => $this->quality($items)];
    }

    private function paragraphEvidence(int $draftId, array $input): array
    {
        $facts = array_column($input['property']['facts'] ?? [], 'value', 'path');
        $claims = array_column($input['claims'] ?? [], null, 'evidence_claim_id');
        $paragraphs = [];
        foreach (DB::table('content_draft_groundings')->where('draft_id', $draftId)->orderBy('id')->get() as $row) {
            if ($row->source_kind === 'property_fact' && array_key_exists($row->property_fact_path, $facts)) {
                $paragraphs[$row->section_position][$row->paragraph_position][] = [
                    'kind' => 'Property fact', 'label' => $row->property_fact_path, 'value' => $facts[$row->property_fact_path],
                ];
            } elseif (isset($claims[$row->evidence_claim_id])) {
                $paragraphs[$row->section_position][$row->paragraph_position][] = [
                    'kind' => 'Destination claim', 'label' => (string) $row->evidence_claim_id,
                    'value' => $claims[$row->evidence_claim_id]['statement'],
                ];
            }
        }

        return $paragraphs;
    }

    /** A quality signal only; it never invalidates or manufactures verified evidence. */
    private function quality(array $items): array
    {
        $domains = [];
        foreach ($items as $item) {
            $domain = preg_replace('/^www\./', '', $item['publisher']);
            $domains[$domain] ??= ['count' => 0, 'official_count' => 0];
            $domains[$domain]['count']++;
            if (in_array($item['source_authority'], ['government', 'official_tourism', 'official_business'], true)) {
                $domains[$domain]['official_count']++;
            }
        }
        $warning = null;
        foreach ($domains as $domain => $counts) {
            if ($counts['official_count'] === 0 && $counts['count'] / count($items) >= 0.8) {
                $warning = 'Most local evidence comes from one non-official domain ('.$domain.'). Seek additional official sources in the next research cycle.';
                break;
            }
        }

        return ['domain_count' => count($domains), 'domains' => array_keys($domains), 'warning' => $warning];
    }
}
