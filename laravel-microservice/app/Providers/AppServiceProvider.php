<?php

namespace App\Providers;

use App\Domain\ContentGeneration\GenerateContentDraft;
use App\Domain\ContentOpportunity\ClassifyContentOpportunity;
use App\Domain\LocalContentResearch\DiscoverDestinationSourcesAwaitingVerification;
use App\Domain\LocalContentResearch\ExecuteDestinationResearch;
use App\Domain\LocalContentResearch\SearchDestinationWebSources;
use App\Domain\LocalContentResearch\UnavailableDestinationResearchExecutor;
use App\Domain\PropertyIntelligence\LocationResolution\ResolvePropertyLocation;
use App\Domain\ResearchEvidence\ClassifyVerifiedEvidence;
use App\Domain\ResearchEvidence\FetchResearchSource;
use App\Domain\SeoContentPlanning\PlanSeoContent;
use App\Infrastructure\Anthropic\AnthropicContentDraftGenerator;
use App\Infrastructure\Anthropic\AnthropicContentOpportunityClassifier;
use App\Infrastructure\Anthropic\AnthropicDestinationResearchProvider;
use App\Infrastructure\Anthropic\AnthropicResearchSourceFetcher;
use App\Infrastructure\Anthropic\AnthropicSeoContentPlanner;
use App\Infrastructure\Anthropic\AnthropicVerifiedEvidenceClassifier;
use App\Infrastructure\Database\ContentMySqlConnection;
use App\Infrastructure\FirstParty\FirstPartyLocationResolver;
use App\Infrastructure\GooglePlaces\GooglePlacesLocationResolver;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Database\Connection;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        Connection::resolverFor('mysql', fn ($pdo, $database, $prefix, $config) => new ContentMySqlConnection($pdo, $database, $prefix, $config));
        $this->app->bind(GenerateContentDraft::class, AnthropicContentDraftGenerator::class);
        $this->app->bind(PlanSeoContent::class, AnthropicSeoContentPlanner::class);
        $this->app->bind(ClassifyContentOpportunity::class,
            AnthropicContentOpportunityClassifier::class);
        $this->app->bind(ClassifyVerifiedEvidence::class,
            AnthropicVerifiedEvidenceClassifier::class);
        $this->app->bind(FetchResearchSource::class, AnthropicResearchSourceFetcher::class);
        $this->app->bind(SearchDestinationWebSources::class, AnthropicDestinationResearchProvider::class);
        $this->app->bind(ResolvePropertyLocation::class, function ($app) {
            $resolver = trim((string) config(
                'property_ingestion.location_resolver',
                'google_places'
            ));

            return match ($resolver) {
                'google_places' => $app->make(GooglePlacesLocationResolver::class),
                '9bnb_source' => $app->make(FirstPartyLocationResolver::class),
                default => throw new \LogicException(
                    'Unsupported property location resolver.'
                ),
            };
        });
        $this->app->bind(ExecuteDestinationResearch::class, fn ($app) => $app->make(
            config('destination_research.provider') === 'anthropic'
                ? DiscoverDestinationSourcesAwaitingVerification::class
                : UnavailableDestinationResearchExecutor::class,
        ));
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        // Signed-in editors are limited per account, so one busy editor (or the 60 s dashboard poll of several)
        // never uses up a bucket shared by everyone behind the same proxy address.
        RateLimiter::for('studio', function (Request $request): Limit {
            $account = Auth::guard('studio')->id();

            return Limit::perMinute(120)->by($account !== null ? 'studio-account:'.$account : 'studio-ip:'.$request->ip());
        });
        // Expiring review links are limited per access grant.
        RateLimiter::for('studio-grant', fn (Request $request): Limit => Limit::perMinute(120)
            ->by('studio-grant:'.(string) $request->route('grant')));
    }
}
