<?php

namespace Tests\Feature;

use App\Models\Medication;
use App\Models\MedicationLog;
use App\Models\Patient;
use App\Models\TreatmentPlan;
use App\Models\TreatmentPlanMedication;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/**
 * Adherence means one thing on every surface: the share of the days a patient
 * was *expected* to take a dose that they actually took one.
 *
 * The regression these lock down is a patient who stops logging. Dividing by
 * recorded rows let them score 100% by going quiet — the admin dashboard, the
 * reports and the mobile app all inherited that bug. A day with no log at all
 * now counts against the patient, exactly like a day recorded as `missed`.
 */
class AdherenceConsistencyTest extends TestCase
{
    use RefreshDatabase;

    private const PLAN_DAYS = 10;

    public function test_days_never_logged_count_against_adherence(): void
    {
        // Ten expected days so far, only the first five ever logged.
        [$patient] = $this->patientWithHistory(takenDays: 5);
        Sanctum::actingAs($this->admin());

        $summary = $this->getJson($this->monitoringUrl($patient))->assertOk()->json('data.summary');

        // assertEquals, not assertSame: PHP's JSON encoder drops the fraction on a
        // whole number (50.0 serialises as 50), which is fine for display.
        // To date — the basis for the risk banner. Today has nothing recorded
        // yet, so it is "due", not missed: 9 days are judged, 5 of them taken.
        $this->assertEquals(self::PLAN_DAYS - 1, $summary['to_date_expected']);
        $this->assertEquals(5, $summary['to_date_taken']);
        $this->assertEquals(55.6, $summary['to_date_rate']);
        // The four silent past days are missed, like the app; today is due.
        $this->assertEquals(4, $summary['not_recorded_days']);
        $this->assertEquals(4, $summary['range_missed_days']);
        $this->assertEquals(55.6, $summary['range_rate']);
        $this->assertTrue($summary['today_due']);
        // The headline is the full course: 5 taken of the whole scheduled course.
        $this->assertEquals(5, $summary['days_taken']);
        $this->assertGreaterThan(self::PLAN_DAYS, $summary['scheduled_days']);
    }

    public function test_a_patient_who_never_logs_reads_zero_not_one_hundred(): void
    {
        [$patient] = $this->patientWithHistory(takenDays: 0);
        Sanctum::actingAs($this->admin());

        $summary = $this->getJson($this->monitoringUrl($patient))->assertOk()->json('data.summary');
        $this->assertEquals(0.0, $summary['adherence_rate']);
        $this->assertEquals(0.0, $summary['to_date_rate']);
    }

    public function test_the_monitoring_calendar_and_the_reports_agree(): void
    {
        [$patient] = $this->patientWithHistory(takenDays: 6);
        Sanctum::actingAs($this->admin());

        $monitoring = $this->getJson($this->monitoringUrl($patient))->json('data.summary');
        $reports = $this->getJson($this->reportsUrl($patient))->json('data.overview');

        // The headline figure is the same full-course number everywhere.
        $this->assertEquals($reports['adherence_rate'], $monitoring['adherence_rate']);
        $this->assertEquals($reports['days_taken'], $monitoring['days_taken']);
        $this->assertEquals($reports['scheduled_days'], $monitoring['scheduled_days']);
        // And over the days already judged (today is still due), 6 of 9.
        $this->assertEquals(66.7, $monitoring['to_date_rate']);
    }

    /**
     * The headline figures are judged over each patient's full scheduled course
     * (start → scheduled end, future days included), NOT the queried date
     * range — so the reports' rate differs from a range cut by design. The
     * number that must agree everywhere is the full-course figure.
     */
    public function test_the_reports_rate_covers_the_full_treatment_window(): void
    {
        // 6 taken of 10 elapsed days; the plan itself runs for 6 months, so the
        // full-course denominator is far larger than the 10 elapsed days.
        [$patient] = $this->patientWithHistory(takenDays: 6);
        Sanctum::actingAs($this->admin());

        $reports = $this->getJson($this->reportsUrl($patient))->json('data.overview');

        $this->assertEquals(6, $reports['days_taken']);
        $this->assertGreaterThan(
            self::PLAN_DAYS,
            $reports['scheduled_days'],
            'the denominator must span the whole scheduled course, not just the queried range',
        );
        $this->assertEquals(
            round(6 / $reports['scheduled_days'] * 100, 1),
            $reports['adherence_rate'],
        );

        // The queried from/to still drives everything else (trend, logs, proofs).
        $this->assertSame(6, $reports['total_doses']);
    }

    public function test_a_day_recorded_as_missed_counts_against_adherence(): void
    {
        // Five taken, five explicitly missed → still 50%, whether the remaining
        // days are silent or marked missed.
        [$patient] = $this->patientWithHistory(takenDays: 5, missedDays: 5);
        Sanctum::actingAs($this->admin());

        $summary = $this->getJson($this->monitoringUrl($patient))->assertOk()->json('data.summary');

        // Today carries an explicit `missed` record, so it is judged, not due.
        $this->assertFalse($summary['today_due']);

        $this->assertEquals(50.0, $summary['to_date_rate']);
        $this->assertEquals(5, $summary['range_missed_days']);
        $this->assertEquals(5, $summary['days_taken']);
    }

    /**
     * Each calendar cell is classified like the patient's app: a silent day in
     * the treatment window is missed, a taken day is taken, and a VOT dose the
     * nurse could not verify needs attention.
     */
    public function test_calendar_days_are_classified_like_the_app(): void
    {
        [$patient] = $this->patientWithHistory(takenDays: 2);
        MedicationLog::where('patient_id', $patient->id)->oldest('scheduled_date')->first()
            ->update(['verification_status' => 'rejected']);
        Sanctum::actingAs($this->admin());

        $days = collect($this->getJson($this->monitoringUrl($patient))->json('data.adherence_by_date'))
            ->keyBy('date');

        $start = now()->subDays(self::PLAN_DAYS - 1);
        $this->assertCount(self::PLAN_DAYS, $days, 'every day in range has a cell');
        $this->assertSame('attention', $days[$start->toDateString()]['status']);
        $this->assertSame('taken', $days[$start->copy()->addDay()->toDateString()]['status']);
        $this->assertSame('missed', $days[$start->copy()->addDays(2)->toDateString()]['status']);
        // Today, with nothing recorded yet, is due — not missed.
        $this->assertSame('due', $days[now()->toDateString()]['status']);
    }

    /**
     * A patient on an active plan that began {@see PLAN_DAYS} days ago.
     *
     * @return array{0: Patient, 1: TreatmentPlanMedication}
     */
    private function patientWithHistory(int $takenDays, int $missedDays = 0): array
    {
        $user = User::factory()->create(['role' => 'patient']);
        $patient = Patient::factory()->forUser($user)->create([
            'registered_by' => $this->admin()->id,
        ]);

        $plan = TreatmentPlan::factory()->create([
            'patient_id' => $patient->id,
            'assigned_by' => $this->admin()->id,
            'status' => 'active',
            'phase' => 'intensive',
            'start_date' => now()->subDays(self::PLAN_DAYS - 1)->toDateString(),
            'expected_end_date' => now()->addMonths(5)->toDateString(),
        ]);

        $pivot = TreatmentPlanMedication::factory()->create([
            'treatment_plan_id' => $plan->id,
            'medication_id' => Medication::factory()->create(['name' => 'Rifampicin'])->id,
            'dosage' => '300mg',
            'frequency' => 'Once daily',
            'preferred_time' => '07:00:00',
        ]);

        // Day 0 is the plan start, so day N is start + N.
        for ($i = 0; $i < $takenDays + $missedDays; $i++) {
            MedicationLog::factory()->create([
                'patient_id' => $patient->id,
                'treatment_plan_medication_id' => $pivot->id,
                'scheduled_date' => now()->subDays(self::PLAN_DAYS - 1)->addDays($i)->toDateString(),
                'scheduled_time' => '07:00:00',
                'status' => $i < $takenDays ? 'taken' : 'missed',
                'taken_at' => $i < $takenDays ? now()->subDays(self::PLAN_DAYS - 1)->addDays($i) : null,
                'observed_by' => null,
            ]);
        }

        return [$patient, $pivot];
    }

    private function monitoringUrl(Patient $patient): string
    {
        return '/api/v1/patients/monitoring?'.http_build_query([
            'patient_id' => $patient->id,
            'from' => now()->subDays(self::PLAN_DAYS - 1)->toDateString(),
            'to' => now()->toDateString(),
        ]);
    }

    private function reportsUrl(Patient $patient): string
    {
        return '/api/v1/reports/medication-adherence?'.http_build_query([
            'patient_id' => $patient->id,
            'from' => now()->subDays(self::PLAN_DAYS - 1)->toDateString(),
            'to' => now()->toDateString(),
        ]);
    }

    private ?User $admin = null;

    private function admin(): User
    {
        return $this->admin ??= User::factory()->create([
            'name' => 'Admin',
            'email' => 'admin@dotsdaily.com',
            'role' => 'admin',
        ]);
    }
}
