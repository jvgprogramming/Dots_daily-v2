<?php

namespace Tests\Feature;

use App\Models\Medication;
use App\Models\MedicationLog;
use App\Models\Patient;
use App\Models\Setting;
use App\Models\TreatmentPlan;
use App\Models\TreatmentPlanMedication;
use App\Models\User;
use App\Support\AppSettings;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/**
 * FDC tablet supply per patient: one row per patient on active treatment,
 * reduced only by days logged as taken.
 */
class PatientSupplyTest extends TestCase
{
    use RefreshDatabase;

    private ?User $adminUser = null;

    public function test_each_patient_is_listed_once_however_many_drugs_the_plan_has(): void
    {
        [$plan] = $this->plan(drugs: 4);
        Sanctum::actingAs($this->admin());

        $items = $this->getJson('/api/v1/patient-supplies')->assertOk()->json('data.items');

        $this->assertCount(1, $items);
        $this->assertSame($plan->id, $items[0]['id']);
        $this->assertSame('untracked', $items[0]['supply_status']);
        // 60 kg → weight band 55–70 kg → 4 tablets a day
        $this->assertSame(4, $items[0]['units_per_day']);
    }

    public function test_dispensing_starts_the_supply_without_touching_inventory(): void
    {
        [$plan, $medication] = $this->plan(drugs: 1, stock: 0);
        Sanctum::actingAs($this->admin());

        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 30])
            ->assertCreated()
            ->assertJsonPath('data.item.remaining', 60)
            ->assertJsonPath('data.item.days_remaining', 30)
            ->assertJsonPath('data.item.supply_status', 'sufficient');

        $this->assertSame(0, $medication->fresh()->quantity);
        $this->assertDatabaseHas('medication_dispensings', ['treatment_plan_id' => $plan->id, 'type' => 'initial', 'quantity' => 60]);
    }

    public function test_only_taken_days_reduce_the_supply_once_per_day(): void
    {
        [$plan] = $this->plan(drugs: 2);
        Sanctum::actingAs($this->admin());
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 45, 'days' => 20])
            ->assertCreated();

        $pivots = $plan->treatmentPlanMedications;
        foreach (['taken', 'late', 'missed', 'skipped'] as $i => $status) {
            $this->log($pivots[0], now()->addDays($i)->toDateString(), $status);
        }
        // Second drug logged taken on the same day as the first: still one day.
        $this->log($pivots[1], now()->toDateString(), 'taken');
        // Before the supply started: not counted.
        $this->log($pivots[0], now()->subDays(5)->toDateString(), 'taken');

        $item = $this->getJson('/api/v1/patient-supplies')->json('data.items.0');

        $this->assertSame(54, $item['remaining']); // 60 − 2 days × 3
        $this->assertSame(18, $item['days_remaining']);
    }

    public function test_refill_adds_to_supply_and_low_status_is_flagged(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());

        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 6])
            ->assertJsonPath('data.item.supply_status', 'low');

        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 2])
            ->assertJsonPath('data.item.remaining', 16) // 12 + 2 days × 2 tablets
            ->assertJsonPath('data.item.supply_status', 'sufficient');

        $this->assertDatabaseHas('medication_dispensings', ['treatment_plan_id' => $plan->id, 'type' => 'refill']);
        $this->assertCount(2, $this->getJson("/api/v1/patient-supplies/{$plan->id}/dispensings")->json('data'));
    }

    public function test_days_must_be_positive(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());

        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 60, 'days' => 0])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('days');

        $this->assertDatabaseCount('medication_dispensings', 0);
    }

    public function test_tablets_follow_the_weight_bands_in_settings_and_weight_is_saved(): void
    {
        // Custom bands: under 50 kg → 2 a day; 50 kg and up → 3 intensive / 6 continuation.
        Setting::updateOrCreate(['group' => 'protocols', 'key' => 'weight_bands'], ['value' => json_encode([
            ['min_kg' => 30, 'max_kg' => 49, 'intensive_tablets' => 2, 'continuation_tablets' => 2],
            ['min_kg' => 50, 'max_kg' => null, 'intensive_tablets' => 3, 'continuation_tablets' => 6],
        ])]);
        AppSettings::flush();

        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());

        // 49.5 kg sits between "to 49" and "from 50": it belongs to the lower band.
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 49.5, 'days' => 30])
            ->assertCreated()
            ->assertJsonPath('data.item.units_per_day', 2)
            ->assertJsonPath('data.item.remaining', 60);
        $this->assertEquals(49.5, (float) $plan->patient->fresh()->weight_kg);

        // Continuation phase uses its own column.
        $plan->update(['phase' => 'continuation']);
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 55, 'days' => 10])
            ->assertCreated()
            ->assertJsonPath('data.item.units_per_day', 6);
        $this->assertDatabaseHas('medication_dispensings', ['treatment_plan_id' => $plan->id, 'type' => 'refill', 'quantity' => 60]);
    }

    public function test_weight_outside_every_band_is_rejected(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());

        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 20, 'days' => 30])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('weight_kg');

        $this->assertDatabaseCount('medication_dispensings', 0);
    }

    public function test_verifying_a_dose_from_dispensed_supply_does_not_deduct_inventory(): void
    {
        Setting::updateOrCreate(['group' => 'inventory', 'key' => 'auto_deduct_on_verify'], ['value' => '1']);
        AppSettings::flush();

        [$plan, $medication] = $this->plan(drugs: 1, stock: 100);
        Sanctum::actingAs($this->admin());
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 45, 'days' => 10])->assertCreated();

        $log = $this->log($plan->treatmentPlanMedications[0], now()->toDateString(), 'taken');
        $this->postJson("/api/v1/medication-logs/{$log->id}/verify")->assertOk();

        $this->assertSame(100, $medication->fresh()->quantity);
    }

    public function test_doses_with_rejected_proof_do_not_use_up_tablets(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 45, 'days' => 10])->assertCreated();

        $pivot = $plan->treatmentPlanMedications[0];
        $this->log($pivot, now()->toDateString(), 'taken', 'rejected');
        $this->log($pivot, now()->addDay()->toDateString(), 'taken', 'resubmission_required');
        // Still waiting for proof: counted, so refill warnings are never late.
        $this->log($pivot, now()->addDays(2)->toDateString(), 'taken', 'awaiting_proof');

        $this->getJson('/api/v1/patient-supplies')
            ->assertJsonPath('data.items.0.remaining', 27); // 30 − 1 day × 3
    }

    public function test_voiding_a_hand_out_removes_it_from_the_supply_and_keeps_it_in_history(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 30])->assertCreated();
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 150])->assertCreated();
        $mistake = $plan->dispensings()->first(); // latest first

        $this->postJson("/api/v1/patient-supplies/dispensings/{$mistake->id}/void", ['reason' => 'Typed 150 days instead of 30'])
            ->assertOk()
            ->assertJsonPath('data.item.remaining', 60)
            ->assertJsonPath('data.item.supply_status', 'sufficient');

        $history = $this->getJson("/api/v1/patient-supplies/{$plan->id}/dispensings")->json('data');
        $this->assertCount(2, $history);
        $this->assertSame('Typed 150 days instead of 30', $history[0]['void_reason']);
        $this->assertDatabaseHas('activity_logs', ['action' => 'medication.dispensing_voided']);

        // Cannot void twice.
        $this->postJson("/api/v1/patient-supplies/dispensings/{$mistake->id}/void", ['reason' => 'Again please'])
            ->assertUnprocessable();
    }

    public function test_voiding_needs_a_reason(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 30])->assertCreated();
        $dispensing = $plan->dispensings()->first();

        $this->postJson("/api/v1/patient-supplies/dispensings/{$dispensing->id}/void", ['reason' => ''])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('reason');

        $this->assertNull($dispensing->fresh()->voided_at);
    }

    public function test_voiding_the_only_hand_out_puts_the_patient_back_to_not_dispensed(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 30])->assertCreated();

        $this->postJson("/api/v1/patient-supplies/dispensings/{$plan->dispensings()->first()->id}/void", ['reason' => 'Wrong patient'])
            ->assertJsonPath('data.item.supply_status', 'untracked');

        // The next hand-out starts tracking again.
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 10])
            ->assertCreated()
            ->assertJsonPath('data.item.remaining', 20);
        $this->assertSame('initial', $plan->dispensings()->first()->type);
    }

    public function test_dashboard_shows_patients_needing_a_refill(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 30, 'days' => 2])->assertCreated();

        $card = collect($this->getJson('/api/v1/dashboard/stats')->assertOk()->json('data.stats'))
            ->firstWhere('title', 'Need Refill');

        $this->assertSame(1, $card['value']);
        $this->assertSame('1 critical', $card['change_note']);
    }

    public function test_patients_cannot_reach_supply_endpoints(): void
    {
        [$plan] = $this->plan(drugs: 1);
        Sanctum::actingAs($this->admin());
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 60, 'days' => 1])->assertCreated();
        $dispensing = $plan->dispensings()->first();

        Sanctum::actingAs(User::factory()->create(['role' => 'patient']));

        $this->getJson('/api/v1/patient-supplies')->assertForbidden();
        $this->postJson("/api/v1/patient-supplies/{$plan->id}/dispense", ['weight_kg' => 60, 'days' => 1])->assertForbidden();
        $this->postJson("/api/v1/patient-supplies/dispensings/{$dispensing->id}/void", ['reason' => 'Not allowed'])->assertForbidden();
        $this->assertNull($dispensing->fresh()->voided_at);
    }

    private function admin(): User
    {
        return $this->adminUser ??= User::factory()->create(['role' => 'admin']);
    }

    private function log(TreatmentPlanMedication $pivot, string $date, string $status, ?string $verification = null): MedicationLog
    {
        return MedicationLog::factory()->create([
            'treatment_plan_medication_id' => $pivot->id,
            'patient_id' => $pivot->treatmentPlan->patient_id,
            'scheduled_date' => $date,
            'status' => $status,
            'observed_by' => null,
            'verification_status' => $verification,
        ]);
    }

    /** @return array{0: TreatmentPlan, 1: Medication} */
    private function plan(int $drugs, int $stock = 10): array
    {
        $patient = Patient::factory()->forUser(User::factory()->create(['role' => 'patient']))->create([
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
        ]);
        $medication = Medication::factory()->create(['quantity' => $stock, 'expiry_date' => now()->addYear()]);
        for ($i = 0; $i < $drugs; $i++) {
            TreatmentPlanMedication::factory()->create([
                'treatment_plan_id' => $plan->id,
                'medication_id' => $i === 0 ? $medication->id : Medication::factory()->create()->id,
            ]);
        }

        return [$plan->fresh('treatmentPlanMedications'), $medication];
    }
}
