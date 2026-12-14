<?php

namespace App\Services\Monitoring;

use App\Models\FollowUpReschedule;
use App\Models\SymptomLog;
use App\Models\TreatmentPlan;
use App\Models\VotSubmission;
use App\Services\Medication\PatientSupplyService;
use App\Support\Adherence;
use App\Support\FollowUps;
use App\Support\Symptoms;
use App\Support\TreatmentRisk;
use Carbon\CarbonImmutable;
use Illuminate\Support\Collection;

/**
 * Dashboard watchlist: one row per patient on active treatment, with what
 * needs attention across the clinical workflow (adherence risk, missed days,
 * tablet supply, follow-ups, red-flag symptoms, video proof to review).
 *
 * Every figure comes from the same helpers the dedicated pages use, so the
 * watchlist never disagrees with Monitoring, Treatments or Medication. All
 * patients are computed together in a handful of grouped queries.
 */
class PatientWatchlistService
{
    /** Days looked back for missed doses and red-flag symptoms. */
    public const RECENT_DAYS = 7;

    public function __construct(private PatientSupplyService $supply) {}

    /** @return list<array<string, mixed>> most urgent first */
    public function rows(): array
    {
        $plans = $this->supply->activePlans();
        if ($plans->isEmpty()) {
            return [];
        }

        $today = CarbonImmutable::today();
        $recentFrom = $today->subDays(self::RECENT_DAYS - 1);
        $ids = $plans->pluck('patient_id')->map(fn ($id) => (int) $id)->all();

        $earliestStart = $plans->min(fn (TreatmentPlan $p) => $p->start_date?->toDateString()) ?? $today->toDateString();
        $logged = Adherence::loggedDaySets($ids, CarbonImmutable::parse($earliestStart), $today);
        $expected = Adherence::expectedDaySets($ids, CarbonImmutable::parse($earliestStart), $today, $logged);

        $supply = $this->supply->snapshots($plans);

        $reschedules = FollowUpReschedule::query()
            ->whereIn('treatment_plan_id', $plans->pluck('id'))
            ->orderByDesc('id')
            ->get()
            ->groupBy('treatment_plan_id');

        $redFlags = SymptomLog::query()
            ->whereIn('patient_id', $ids)
            ->whereDate('recorded_date', '>=', $recentFrom->toDateString())
            ->get(['patient_id', 'symptom_type', 'severity'])
            ->filter(fn (SymptomLog $s) => Symptoms::isRedFlagReport($s->symptom_type, (string) $s->severity))
            ->countBy('patient_id');

        $pendingVot = VotSubmission::query()
            ->whereIn('patient_id', $ids)
            ->where('status', VotSubmission::STATUS_PENDING)
            ->get(['patient_id'])
            ->countBy('patient_id');

        return $plans
            ->map(fn (TreatmentPlan $plan) => $this->row(
                $plan,
                $today,
                $recentFrom,
                $logged[$plan->patient_id] ?? [],
                $expected[$plan->patient_id] ?? [],
                $supply[$plan->id],
                $reschedules->get($plan->id) ?? collect(),
                (int) ($redFlags[$plan->patient_id] ?? 0),
                (int) ($pendingVot[$plan->patient_id] ?? 0),
            ))
            ->sortBy([['attention_score', 'desc'], ['patient_name', 'asc']])
            ->values()
            ->all();
    }

    /**
     * @param  array<string, string>  $logged  date => status
     * @param  array<string, true>  $expected  date => true
     */
    private function row(
        TreatmentPlan $plan,
        CarbonImmutable $today,
        CarbonImmutable $recentFrom,
        array $logged,
        array $expected,
        array $supply,
        Collection $reschedules,
        int $redFlags,
        int $pendingVot,
    ): array {
        $start = $plan->start_date ? CarbonImmutable::parse($plan->start_date)->startOfDay() : null;
        $todayKey = $today->toDateString();

        // Adherence to date, exactly as Monitoring judges risk: this plan's
        // days only, and today not held against the patient while nothing is
        // recorded for it yet.
        $toDate = array_filter(
            $expected,
            fn ($_, string $date) => (! $start || $date >= $start->toDateString())
                && ($date !== $todayKey || isset($logged[$todayKey])),
            ARRAY_FILTER_USE_BOTH,
        );
        $toDateRate = Adherence::summarize([$toDate], [$logged])['rate'];
        $risk = TreatmentRisk::for($plan, $toDateRate, $today);

        // Missed: an expected day in the window with nothing taken. Days held
        // for review (flagged / proof not accepted) are not counted as missed.
        $missedRecent = 0;
        foreach (array_keys($toDate) as $date) {
            $status = $logged[$date] ?? null;
            if ($date >= $recentFrom->toDateString() && ! Adherence::countsAsTaken($status)
                && ! in_array($status, ['flagged', 'unverified'], true)) {
                $missedRecent++;
            }
        }

        $lastDate = $logged === [] ? null : max(array_keys($logged));

        // Day X of Y — counted like Monitoring: both ends inclusive.
        $day = $total = null;
        if ($start && $plan->expected_end_date) {
            $total = max(1, (int) $start->diffInDays(CarbonImmutable::parse($plan->expected_end_date)->startOfDay()) + 1);
            $day = $today->lt($start) ? 0 : min($total, (int) $start->diffInDays($today) + 1);
        }

        $followUp = FollowUps::nextFor($plan, $today, $reschedules->all());

        $reasons = array_values(array_filter([
            match ($risk) {
                TreatmentRisk::HIGH_RISK => 'High-risk adherence',
                TreatmentRisk::OVERDUE => 'Past expected end date',
                TreatmentRisk::WATCH => 'Adherence on watch',
                default => null,
            },
            $missedRecent > 0 ? "{$missedRecent} missed day".($missedRecent > 1 ? 's' : '').' this week' : null,
            match ($supply['supply_status']) {
                PatientSupplyService::STATUS_OUT => 'Out of medicine',
                PatientSupplyService::STATUS_CRITICAL => 'Critical medicine supply',
                PatientSupplyService::STATUS_LOW => 'Low medicine supply',
                PatientSupplyService::STATUS_UNTRACKED => 'Tablets not yet dispensed',
                default => null,
            },
            ($followUp['status'] ?? null) === 'overdue' ? 'Follow-up overdue' : null,
            $redFlags > 0 ? "{$redFlags} red-flag symptom".($redFlags > 1 ? 's' : '') : null,
            $pendingVot > 0 ? "{$pendingVot} proof".($pendingVot > 1 ? 's' : '').' to review' : null,
        ]));

        // Ordering weight: clinical danger first, then things to act on soon.
        $score = match ($risk) {
            TreatmentRisk::HIGH_RISK, TreatmentRisk::OVERDUE => 30,
            TreatmentRisk::WATCH => 10,
            default => 0,
        }
        + ($redFlags > 0 ? 30 : 0)
        + match ($supply['supply_status']) {
            PatientSupplyService::STATUS_OUT => 25,
            PatientSupplyService::STATUS_CRITICAL => 20,
            PatientSupplyService::STATUS_LOW => 8,
            PatientSupplyService::STATUS_UNTRACKED => 5,
            default => 0,
        }
        + (($followUp['status'] ?? null) === 'overdue' ? 15 : 0)
        + min($missedRecent, self::RECENT_DAYS) * 2
        + ($pendingVot > 0 ? 3 : 0);

        return [
            'patient_id' => $plan->patient_id,
            'plan_id' => $plan->id,
            'patient_name' => $plan->patient->displayName(),
            'health_id_number' => $plan->patient->health_id_number,
            'regimen_type' => $plan->regimen_type,
            'phase' => $plan->phase,
            'treatment_day' => $day,
            'treatment_total_days' => $total,
            'adherence_to_date' => $toDateRate,
            'risk' => $risk,
            'last_dose_date' => $lastDate,
            'last_dose_status' => $lastDate ? $logged[$lastDate] : null,
            'missed_days_recent' => $missedRecent,
            'supply_status' => $supply['supply_status'],
            'supply_days_remaining' => $supply['days_remaining'],
            'supply_remaining' => $supply['remaining'],
            'supply_run_out_date' => $supply['run_out_date'],
            'next_follow_up' => $followUp['date'] ?? null,
            'next_follow_up_status' => $followUp['status'] ?? 'none',
            'red_flag_symptoms_recent' => $redFlags,
            'pending_vot_reviews' => $pendingVot,
            'attention_reasons' => $reasons,
            'attention_score' => $score,
            'needs_attention' => $score > 0,
        ];
    }
}
