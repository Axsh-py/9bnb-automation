<?php

namespace Tests\Unit;

use App\Domain\DestinationIntelligence\DetermineDestinationResearchWindow;
use App\Models\DestinationResearchState;
use Carbon\CarbonImmutable;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class DestinationResearchWindowTest extends TestCase
{
    public function test_three_day_cadence_and_exact_fallback_boundary(): void
    {
        $policy = new DetermineDestinationResearchWindow;
        $day0 = CarbonImmutable::parse('2026-09-01T12:00:00Z');
        $state = new DestinationResearchState(['status' => 'succeeded_no_change',
            'initial_researched_at' => $day0, 'last_researched_at' => $day0,
            'next_research_at' => $policy->nextResearchAt($day0)]);
        $this->assertFalse($policy->handle($state, $day0)['eligible']);
        $this->assertFalse($policy->handle($state, $day0->addDays(3)->subSecond())['eligible']);
        $window = $policy->handle($state, $day0->addDays(3));
        $this->assertTrue($window['eligible']);
        $this->assertTrue($window['window_started_at']->equalTo($day0));
        $this->assertFalse($policy->fallbackEligible($state, $day0->addDays(3), true, 0));
        $this->assertFalse($policy->fallbackEligible($state, $day0->addDays(7)->subSecond(), true, 0));
        $this->assertTrue($policy->fallbackEligible($state, $day0->addDays(7), true, 0));
        $this->assertTrue($policy->fallbackWindow($state, $day0->addDays(7), true, 0)['window_started_at']->equalTo($day0));
        $this->assertNull($policy->fallbackWindow($state, $day0->addDays(3), true, 0));
        $this->assertFalse($policy->fallbackEligible($state, $day0->addDays(7), true, 1));
        $this->assertFalse($policy->fallbackEligible($state, $day0->addDays(7), false, 0));
        $this->assertFalse($policy->fallbackEligible($state, $day0->addDays(7), true, null));
        $this->assertSame('succeeded_no_change', $state->status);
    }

    public static function operationalStates(): array
    {
        return [['pending'], ['failed'], ['deferred'], ['running']];
    }

    #[DataProvider('operationalStates')]
    public function test_operational_recovery_is_not_normal_cadence(string $status): void
    {
        $now = CarbonImmutable::parse('2026-09-10T12:00:00Z');
        $state = new DestinationResearchState(['status' => $status,
            'initial_researched_at' => $now->subDays(9), 'next_research_at' => $now->subDays(6)]);
        $this->assertFalse((new DetermineDestinationResearchWindow)->handle($state, $now)['eligible']);
        $this->assertSame($status, $state->status);
    }
}
