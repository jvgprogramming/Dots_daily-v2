<?php

namespace App\Console\Commands;

use App\Models\Patient;
use App\Models\TreatmentPlan;
use App\Services\Medication\RegimenPrescriber;
use App\Services\PatientRegistrationService;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

/**
 * Makes sure every patient can log a dose from the mobile app: each patient
 * gets an active treatment plan, and every active plan gets its regimen's
 * medicines. Without both, the app reports "no active treatment regimen" and
 * blocks dose logging and video proof.
 *
 * Safe to re-run: a patient who already has an active plan keeps it, and a
 * plan that already has medicines is left untouched (dose logs hang off them).
 */
class EnsureActiveRegimens extends Command
{
    protected $signature = 'treatment-plans:ensure-active
        {--regimen=2HRZE/4HR : Regimen for patients who have no plan at all}
        {--start= : Start date for new plans (Y-m-d, default today)}
        {--dry-run : List what would change without changing anything}';

    protected $description = 'Give every patient an active treatment plan with its regimen medicines';

    public function handle(RegimenPrescriber $prescriber): int
    {
        $regimen = (string) $this->option('regimen');
        $start = $this->option('start') ?: now()->toDateString();
        $dry = (bool) $this->option('dry-run');

        $patients = Patient::query()
            ->with(['treatmentPlans' => fn ($q) => $q->where('status', 'active')->withCount('treatmentPlanMedications')])
            ->orderBy('id')
            ->get();

        $created = $filled = $skipped = 0;

        foreach ($patients as $patient) {
            $who = trim("{$patient->first_name} {$patient->last_name}") ?: "patient #{$patient->id}";
            $plan = $patient->treatmentPlans->sortByDesc('start_date')->first();

            if ($plan && $plan->treatment_plan_medications_count > 0) {
                continue; // Already able to log doses.
            }

            if ($dry) {
                $this->line($plan
                    ? "Would add {$plan->regimen_type} medicines to plan #{$plan->id} ({$who})"
                    : "Would create an active {$regimen} plan starting {$start} for {$who}");

                continue;
            }

            DB::transaction(function () use ($patient, $plan, $regimen, $start, $prescriber, $who, &$created, &$filled, &$skipped) {
                if (! $plan) {
                    // Same shape registration creates (PatientRegistrationService).
                    $plan = TreatmentPlan::create([
                        'patient_id' => $patient->id,
                        'assigned_by' => $patient->registered_by,
                        'plan_name' => 'TB Treatment — new',
                        'regimen_type' => $regimen,
                        'phase' => 'intensive',
                        'start_date' => $start,
                        'expected_end_date' => PatientRegistrationService::expectedEndDate($start, $regimen)->toDateString(),
                        'status' => 'active',
                        'notes' => 'Created by treatment-plans:ensure-active so the patient can log doses.',
                    ]);
                    $created++;
                }

                $added = $prescriber->prescribe($plan);
                if ($added > 0) {
                    $filled++;
                    $this->info("{$who}: plan #{$plan->id} ({$plan->regimen_type}) now has {$added} medicines");
                } else {
                    $skipped++;
                    $this->warn("{$who}: plan #{$plan->id} has no standard medicines for {$plan->regimen_type} — prescribe by hand");
                }
            });
        }

        if (! $dry) {
            $this->newLine();
            $this->info("Created {$created} plans, filled {$filled} with medicines, {$skipped} need manual prescribing.");
        }

        return self::SUCCESS;
    }
}
