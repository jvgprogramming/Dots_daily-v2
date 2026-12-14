<?php

namespace Tests\Feature;

use App\Models\MedicationLog;
use App\Models\Patient;
use App\Models\SymptomLog;
use App\Models\TreatmentPlan;
use App\Models\TreatmentPlanMedication;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Dashboard watchlist: one row per patient on active treatment, most urgent first. */
class PatientWatchlistTest extends TestCase
{
    use RefreshDatabase;

    private ?User $adminUser = null;

    public function test_patients_needing_attention_come_first_with_their_reasons(): void
    {
        $steady = $this->patientOnTreatment('Ana', 'Steady');
        $struggling = $this->patientOnTreatment('Ben', 'Struggling');
        Sanctum::actingAs($this->admin());

        // Steady: every day taken, tablets dispensed.
        foreach (range(1, 10) as $daysAgo) {
            $this->log($steady, now()->subDays($daysAgo)->toDateString(), 'taken');
        }
        $this->postJson("/api/v1/patient-supplies/{$steady->id}/dispense", ['weight_kg' => 60, 'days' => 30])->assertCreated();

        // Struggling: nothing taken, a red-flag symptom, no tablets yet.
        SymptomLog::factory()->create([
            'patient_id' => $struggling->patient_id,
            'symptom_type' => 'coughing_blood',
            'severity' => 'moderate',
            'recorded_date' => now()->toDateString(),
        ]);

        $items = $this->getJson('/api/v1/dashboard/watchlist')->assertOk()->json('data.items');

        $this->assertCount(2, $items);
        $this->assertSame('Ben Struggling', $items[0]['patient_name']);
        $this->assertSame('high_risk', $items[0]['risk']);
        $this->assertSame(1, $items[0]['red_flag_symptoms_recent']);
        $this->assertTrue($items[0]['needs_attention']);
        $this->assertContains('1 red-flag symptom', $items[0]['attention_reasons']);
        $this->assertContains('Tablets not yet dispensed', $items[0]['attention_reasons']);

        $this->assertSame('Ana Steady', $items[1]['patient_name']);
        $this->assertSame('on_track', $items[1]['risk']);
        $this->assertSame(0, $items[1]['missed_days_recent']);
        $this->assertSame('taken', $items[1]['last_dose_status']);
        $this->assertFalse($items[1]['needs_attention']);
    }

    public function test_risk_matches_the_monitoring_page(): void
    {
        $plan = $this->patientOnTreatment('Cara', 'Mixed');
        // 7 of 10 days taken → 70% to date → high risk.
        foreach (range(1, 10) as $daysAgo) {
            $this->log($plan, now()->subDays($daysAgo)->toDateString(), $daysAgo <= 7 ? 'taken' : 'missed');
        }
        Sanctum::actingAs($this->admin());

        $row = $this->getJson('/api/v1/dashboard/watchlist')->json('data.items.0');
        $monitoring = $this->getJson("/api/v1/patients/monitoring?patient_id={$plan->patient_id}")->assertOk();

        $this->assertSame($monitoring->json('data.progress.risk'), $row['risk']);
        $this->assertEquals($monitoring->json('data.summary.to_date_rate'), $row['adherence_to_date']);
        $this->assertSame(11, $row['treatment_day']);
    }

    public function test_only_admins_can_see_the_watchlist(): void
    {
        Sanctum::actingAs(User::factory()->create(['role' => 'staff']));
        $this->getJson('/api/v1/dashboard/watchlist')->assertForbidden();

        Sanctum::actingAs(User::factory()->create(['role' => 'patient']));
        $this->getJson('/api/v1/dashboard/watchlist')->assertForbidden();
    }

    private function admin(): User
    {
        return $this->adminUser ??= User::factory()->create(['role' => 'admin']);
    }

    private function patientOnTreatment(string $first, string $last): TreatmentPlan
    {
        $patient = Patient::factory()->forUser(User::factory()->create(['role' => 'patient']))->create([
            'first_name' => $first,
            'last_name' => $last,
            'registered_by' => $this->admin()->id,
            'weight_kg' => 60,
        ]);
        $plan = TreatmentPlan::factory()->create([
            'patient_id' => $patient->id,
            'assigned_by' => $this->admin()->id,
            'status' => 'active',
            'phase' => 'intensive',
            'start_date' => now()->subDays(10)->toDateString(),
            'expected_end_date' => now()->addMonths(5)->toDateString(),
            'actual_end_date' => null,
        ]);
        TreatmentPlanMedication::factory()->create(['treatment_plan_id' => $plan->id]);

        return $plan->fresh('treatmentPlanMedications');
    }

    private function log(TreatmentPlan $plan, string $date, string $status): void
    {
        MedicationLog::factory()->create([
            'treatment_plan_medication_id' => $plan->treatmentPlanMedications[0]->id,
            'patient_id' => $plan->patient_id,
            'scheduled_date' => $date,
            'status' => $status,
            'observed_by' => null,
            'flagged_at' => null,
            'verification_status' => null,
        ]);
    }
}
