<?php

namespace App\Support;

use App\Models\TreatmentPlan;
use Carbon\CarbonImmutable;

/**
 * The risk flag for a treatment plan, shared by Daily Monitoring and the
 * dashboard watchlist so both always show the same badge.
 *
 * Most severe first. The adherence bands come from Settings → Clinical rules.
 * `$toDateRate` is adherence from plan start to today (not the full course,
 * which counts days still ahead and is low by design early in treatment).
 */
final class TreatmentRisk
{
    public const ON_TRACK = 'on_track';

    public const WATCH = 'watch';

    public const HIGH_RISK = 'high_risk';

    public const OVERDUE = 'overdue';

    public const DISCONTINUED = 'discontinued';

    public const INTERRUPTED = 'interrupted';

    public static function for(TreatmentPlan $plan, ?float $toDateRate, ?CarbonImmutable $today = null): string
    {
        $today ??= CarbonImmutable::today();
        $expectedEnd = $plan->expected_end_date ? CarbonImmutable::parse($plan->expected_end_date)->startOfDay() : null;
        $active = $plan->status === 'active';

        return match (true) {
            $plan->status === 'discontinued' => self::DISCONTINUED,
            $plan->status === 'interrupted' => self::INTERRUPTED,
            $active && $expectedEnd?->lt($today) && $plan->actual_end_date === null => self::OVERDUE,
            $active && $toDateRate !== null && $toDateRate < AppSettings::int('clinical.risk_high_below', 80) => self::HIGH_RISK,
            $active && $toDateRate !== null && $toDateRate < AppSettings::int('clinical.risk_watch_below', 90) => self::WATCH,
            default => self::ON_TRACK,
        };
    }
}
