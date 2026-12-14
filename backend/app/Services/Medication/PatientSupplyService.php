<?php

namespace App\Services\Medication;

use App\Models\MedicationDispensing;
use App\Models\Patient;
use App\Models\TreatmentPlan;
use App\Models\User;
use App\Support\AppSettings;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * How many 4-in-1 FDC tablets each patient has left at home.
 *
 * One supply per patient's treatment plan. Dispensing records what the patient
 * was handed. After that, only days logged as taken/late reduce the supply
 * (units_per_day tablets each). It is computed from the dose logs rather than
 * stored, so missed doses never count, a corrected log is reflected straight
 * away, and a day is counted at most once.
 */
class PatientSupplyService
{
    public const STATUS_UNTRACKED = 'untracked';
    public const STATUS_SUFFICIENT = 'sufficient';
    public const STATUS_LOW = 'low';
    public const STATUS_CRITICAL = 'critical';
    public const STATUS_OUT = 'out';

    public static function lowDays(): int
    {
        return AppSettings::int('inventory.supply_low_days', 7);
    }

    public static function criticalDays(): int
    {
        return AppSettings::int('inventory.supply_critical_days', 3);
    }

    /** FDC tablets a day for the patient's weight (Settings → weight bands), or null. */
    public static function suggestedTabletsPerDay(?Patient $patient, ?string $phase): ?int
    {
        $kg = $patient?->weight_kg;
        if ($kg === null) {
            return null;
        }
        $key = $phase === 'continuation' ? 'continuation_tablets' : 'intensive_tablets';
        foreach (AppSettings::json('protocols.weight_bands') as $band) {
            $min = $band['min_kg'] ?? 0;
            $max = $band['max_kg'] ?? null;
            if ($kg >= $min && ($max === null || $kg <= $max)) {
                return isset($band[$key]) ? (int) $band[$key] : null;
            }
        }

        return null;
    }

    /** Add `$quantity` tablets to the patient's supply. The first dispense starts tracking. */
    public function dispense(TreatmentPlan $plan, int $quantity, int $unitsPerDay, ?string $notes, User $by): MedicationDispensing
    {
        return DB::transaction(function () use ($plan, $quantity, $unitsPerDay, $notes, $by) {
            $plan = TreatmentPlan::query()->lockForUpdate()->findOrFail($plan->id);
            $isRefill = $plan->hasTrackedSupply();

            if (! $isRefill) {
                $plan->supply_started_on = now()->toDateString();
            }
            $plan->units_per_day = $unitsPerDay;
            $plan->save();

            return MedicationDispensing::create([
                'treatment_plan_id' => $plan->id,
                'patient_id' => $plan->patient_id,
                'type' => $isRefill ? MedicationDispensing::TYPE_REFILL : MedicationDispensing::TYPE_INITIAL,
                'quantity' => $quantity,
                'notes' => $notes,
                'dispensed_by' => $by->id,
            ]);
        });
    }

    /**
     * Supply figures for many plans in two grouped queries.
     *
     * @param  Collection<int, TreatmentPlan>  $plans
     * @return array<int, array<string, mixed>> keyed by plan id
     */
    public function snapshots(Collection $plans): array
    {
        $ids = $plans->pluck('id')->all();
        if ($ids === []) {
            return [];
        }

        $dispensed = MedicationDispensing::query()
            ->whereIn('treatment_plan_id', $ids)
            ->groupBy('treatment_plan_id')
            ->selectRaw('treatment_plan_id, SUM(quantity) as total, MAX(created_at) as last_at')
            ->get()
            ->keyBy('treatment_plan_id');

        // Distinct days logged taken/late since the supply started. The FDC
        // dose is one intake a day however many drug rows the plan has.
        $takenDays = DB::table('medication_logs as l')
            ->join('treatment_plan_medication as m', 'm.id', '=', 'l.treatment_plan_medication_id')
            ->join('treatment_plans as p', 'p.id', '=', 'm.treatment_plan_id')
            ->whereIn('p.id', $ids)
            ->whereNotNull('p.supply_started_on')
            ->whereColumn('l.scheduled_date', '>=', 'p.supply_started_on')
            ->whereIn('l.status', ['taken', 'late'])
            ->groupBy('p.id')
            ->selectRaw('p.id as pid, COUNT(DISTINCT l.scheduled_date) as days')
            ->pluck('days', 'pid');

        $out = [];
        foreach ($plans as $plan) {
            $out[$plan->id] = $this->compute(
                $plan,
                (int) ($dispensed[$plan->id]->total ?? 0),
                (int) ($takenDays[$plan->id] ?? 0),
                $dispensed[$plan->id]->last_at ?? null,
            );
        }

        return $out;
    }

    public function snapshot(TreatmentPlan $plan): array
    {
        return $this->snapshots(collect([$plan]))[$plan->id];
    }

    private function compute(TreatmentPlan $plan, int $dispensed, int $takenDays, ?string $lastDispensedAt): array
    {
        $suggested = self::suggestedTabletsPerDay($plan->patient, $plan->phase);

        if (! $plan->hasTrackedSupply()) {
            return [
                'tracked' => false,
                'units_per_day' => $plan->units_per_day ?? $suggested,
                'total_dispensed' => 0,
                'units_taken' => 0,
                'remaining' => null,
                'days_remaining' => null,
                'run_out_date' => null,
                'supply_status' => self::STATUS_UNTRACKED,
                'supply_started_on' => null,
                'last_dispensed_at' => null,
            ];
        }

        $perDay = max(1, (int) $plan->units_per_day);
        $taken = $takenDays * $perDay;
        $remaining = max(0, $dispensed - $taken);
        $days = intdiv($remaining, $perDay);

        $status = match (true) {
            $remaining === 0 => self::STATUS_OUT,
            $days <= self::criticalDays() => self::STATUS_CRITICAL,
            $days <= self::lowDays() => self::STATUS_LOW,
            default => self::STATUS_SUFFICIENT,
        };

        return [
            'tracked' => true,
            'units_per_day' => $perDay,
            'total_dispensed' => $dispensed,
            'units_taken' => $taken,
            'remaining' => $remaining,
            'days_remaining' => $days,
            'run_out_date' => now()->addDays($days)->toDateString(),
            'supply_status' => $status,
            'supply_started_on' => $plan->supply_started_on?->toDateString(),
            'last_dispensed_at' => $lastDispensedAt ? Carbon::parse($lastDispensedAt)->toIso8601String() : null,
        ];
    }
}
