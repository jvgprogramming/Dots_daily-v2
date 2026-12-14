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
use Illuminate\Validation\ValidationException;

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

    /** Settings → Protocols → Weight-band Dosing. */
    public static function weightBands(): array
    {
        return AppSettings::json('protocols.weight_bands');
    }

    /**
     * FDC tablets a day for a body weight and treatment phase, from the weight
     * bands in Settings. "To 37 kg" covers everything below 38 kg, so a weight
     * like 37.5 kg never falls between two bands. Null when no band covers it.
     */
    public static function tabletsPerDay(float $kg, ?string $phase): ?int
    {
        $key = $phase === 'continuation' ? 'continuation_tablets' : 'intensive_tablets';
        foreach (self::weightBands() as $band) {
            $min = (float) ($band['min_kg'] ?? 0);
            $max = $band['max_kg'] ?? null;
            if ($kg >= $min && ($max === null || $kg < (float) $max + 1)) {
                $tablets = (int) ($band[$key] ?? 0);

                return $tablets > 0 ? $tablets : null;
            }
        }

        return null;
    }

    public static function suggestedTabletsPerDay(?Patient $patient, ?string $phase): ?int
    {
        return $patient?->weight_kg !== null ? self::tabletsPerDay((float) $patient->weight_kg, $phase) : null;
    }

    /**
     * Dispense `$days` of tablets, dosed from the patient's weight band. The
     * weight is saved on the patient record when it changed. The first
     * dispense starts tracking; later ones are refills.
     */
    public function dispense(TreatmentPlan $plan, float $weightKg, int $days, ?string $notes, User $by): MedicationDispensing
    {
        $perDay = self::tabletsPerDay($weightKg, $plan->phase);
        if ($perDay === null) {
            throw ValidationException::withMessages([
                'weight_kg' => "No weight band covers {$weightKg} kg. Add one in Settings → Protocols → Weight-band Dosing.",
            ]);
        }

        return DB::transaction(function () use ($plan, $weightKg, $days, $perDay, $notes, $by) {
            $plan = TreatmentPlan::query()->lockForUpdate()->findOrFail($plan->id);
            $isRefill = $plan->hasTrackedSupply();

            $patient = $plan->patient;
            if ($patient && (float) $patient->weight_kg !== $weightKg) {
                $patient->update(['weight_kg' => $weightKg]);
            }

            if (! $isRefill) {
                $plan->supply_started_on = now()->toDateString();
            }
            $plan->units_per_day = $perDay;
            $plan->save();

            $quantity = $perDay * $days;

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
     * Void a hand-out entered by mistake. It stays in the history but no
     * longer counts. Voiding the last counting hand-out puts the patient back
     * to "not dispensed", so the next dispense starts tracking afresh.
     */
    public function void(MedicationDispensing $dispensing, string $reason, User $by): MedicationDispensing
    {
        if ($dispensing->isVoided()) {
            throw ValidationException::withMessages(['reason' => 'This hand-out was already voided.']);
        }

        return DB::transaction(function () use ($dispensing, $reason, $by) {
            $plan = TreatmentPlan::query()->lockForUpdate()->findOrFail($dispensing->treatment_plan_id);

            $dispensing->update([
                'voided_at' => now(),
                'voided_by' => $by->id,
                'void_reason' => $reason,
            ]);

            if (! $plan->dispensings()->notVoided()->exists()) {
                $plan->update(['supply_started_on' => null, 'units_per_day' => null]);
            }

            return $dispensing;
        });
    }

    /**
     * Active plans, one per patient (their latest), with the patient loaded.
     *
     * @return Collection<int, TreatmentPlan>
     */
    public function activePlans(): Collection
    {
        return TreatmentPlan::query()
            ->where('status', 'active')
            ->whereHas('patient')
            ->with('patient.user:id,name')
            ->orderByDesc('start_date')
            ->get()
            ->unique('patient_id')
            ->sortBy('patient_id')
            ->values();
    }

    /**
     * Headline counts over the given snapshots (Medication page and Dashboard).
     *
     * @param  array<int, array<string, mixed>>  $snapshots
     */
    public static function summarize(array $snapshots): array
    {
        $counts = array_count_values(array_column($snapshots, 'supply_status'));

        return [
            'patients_on_treatment' => count($snapshots),
            'not_dispensed' => $counts[self::STATUS_UNTRACKED] ?? 0,
            'low' => $counts[self::STATUS_LOW] ?? 0,
            'critical' => $counts[self::STATUS_CRITICAL] ?? 0,
            'out' => $counts[self::STATUS_OUT] ?? 0,
            'low_days' => self::lowDays(),
            'critical_days' => self::criticalDays(),
        ];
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
            ->notVoided()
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
            // Proof rejected or sent back: not accepted as taken, so the
            // tablets aren't counted as used (matches Monitoring and Reports).
            // Doses still awaiting proof do count, so refill warnings are not late.
            ->where(fn ($q) => $q->whereNull('l.verification_status')
                ->orWhereNotIn('l.verification_status', ['rejected', 'resubmission_required']))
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
