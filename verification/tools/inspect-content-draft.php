<?php

// Read-only inspection. Never export provider payloads, prompts, tokens or configuration secrets.
use App\Models\ContentDraft;
use App\Models\SeoContentPlan;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;

$options = getopt('', ['app:', 'draft:', 'output:']);
$root = rtrim($options['app'] ?? '', '/\\');
$draftId = filter_var($options['draft'] ?? null, FILTER_VALIDATE_INT);
$output = $options['output'] ?? '';
if (! is_file($root.'/vendor/autoload.php') || ! $draftId || ! is_dir($output)) {
    fwrite(STDERR, "Provide --app, a positive --draft and an existing --output directory.\n");
    exit(1);
}
require $root.'/vendor/autoload.php';
$app = require $root.'/bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
$draft = ContentDraft::with(['sections', 'groundings', 'linkIntents'])->findOrFail($draftId);
$context = DB::table('content_generation_contexts')->where('request_id', $draft->request_id)->sole();
$plan = SeoContentPlan::findOrFail($context->seo_plan_id);
$opportunity = DB::table('content_opportunities')->where('id', $draft->opportunity_id)->sole();
$finalization = DB::table('destination_research_finalizations')->where('id', $opportunity->finalization_id)
    ->first(['id', 'destination_id', 'research_run_id', 'assessment_id', 'verification_id', 'status', 'usable_evidence_count', 'meaningful_change_detected']);
$claims = DB::table('destination_evidence_claims')->whereIn('id', $draft->groundings->pluck('evidence_claim_id')->filter()->unique())
    ->get(['id', 'destination_id', 'source_evidence_id', 'category', 'statement', 'event_date']);
$out = [
    'verified_at' => now()->toIso8601String(), 'draft' => $draft->toArray(), 'context' => $context, 'seo_plan' => $plan->toArray(),
    'opportunity' => $opportunity, 'finalization' => $finalization,
    'destination' => DB::table('destinations')->where('id', $draft->destination_id)->first(['id', 'name', 'city', 'region', 'country', 'country_code']),
    'property' => DB::table('property_snapshots')->where('id', $context->property_snapshot_id)->first(['id', 'source_system', 'source_property_id', 'destination_id', 'title', 'description', 'property_type', 'listing_type', 'bedrooms', 'bathrooms', 'guest_capacity', 'nightly_price', 'currency', 'amenities', 'features', 'is_current']),
    'claims' => $claims,
    'sources' => DB::table('destination_source_evidence')->whereIn('id', $claims->pluck('source_evidence_id'))->get(['id', 'canonical_url', 'verification_status']),
    'generation' => DB::table('content_generation_evaluations')->where('id', $draft->evaluation_id)->first(['id', 'request_id', 'status', 'reason_code', 'attempt_count', 'failure_count', 'completed_at']),
    'seo_evaluation' => DB::table('seo_content_plan_evaluations')->where('id', $plan->evaluation_id)->first(['id', 'status', 'reason_code', 'attempt_count', 'failure_count', 'completed_at', 'editorial_revision_id']),
    'verification' => DB::table('destination_evidence_verifications')->where('id', $finalization->verification_id)->first(['id', 'status', 'verified_source_count', 'verified_claim_count', 'failure_count']),
    'assessment' => DB::table('destination_evidence_assessments')->where('id', $finalization->assessment_id)->first(['id', 'status', 'outcome']),
    'failed_jobs' => DB::table('failed_jobs')->count(), 'google_places_enabled' => config('google_places.enabled'),
    'app_debug' => config('app.debug'),
];
$revisionId = $out['seo_evaluation']->editorial_revision_id;
$out['revision'] = $revisionId === null ? null : DB::table('content_editorial_revisions')->where('id', $revisionId)->sole();
$out['original_draft'] = $revisionId === null ? null : DB::table('content_drafts')->where('id', $out['revision']->parent_draft_id)
    ->first(['id', 'body_hash', 'word_count', 'review_status', 'publication_status']);
Artisan::call('horizon:status');
$out['horizon_status'] = trim(Artisan::output());
file_put_contents($output.'/records.json', json_encode($out, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR));
Artisan::call('content:preview-draft', ['draft' => $draftId]);
file_put_contents($output.'/preview-url.txt', trim(Artisan::output()));
echo "Persisted draft lineage and expiring preview link exported without secrets.\n";
