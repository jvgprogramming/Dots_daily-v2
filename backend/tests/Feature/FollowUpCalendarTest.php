<?php

namespace Tests\Feature;

use App\Models\FollowUpReschedule;
use App\Models\Patient;
use App\Models\TreatmentPlan;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/** Follow-up calendar on the Treatments page: every visit in a date range. */
class FollowUpCalendarTest extends TestCase
{
    use RefreshDatabase;

    private ?User $adminUser = null;

    protected function setUp(): void
    {
        parent::setUp();
        $this->travelTo('2026-03-05 09:00:00');
    }

    public function test_lists_each_visit_in_range_with_status_and_reschedules(): void
    {
        $plan = $this->plan('2026-01-10');
        // Apr 10 visit moved to Mar 25: inside the range now.
        FollowUpReschedule::create([
            'treatment_plan_id' => $plan->id,
            'patient_id' => $plan->patient_id,
            'original_date' => '2026-04-10',
            'new_date' => '2026-03-25',
            'rescheduled_at' => '2026-03-01',
            'reason' => 'Clinic closed',
            'rescheduled_by' => $this->admin()->id,
        ]);
        // Not active: never on the calendar.
        $this->plan('2026-01-10', 'completed');

        Sanctum::actingAs(User::factory()->create(['role' => 'staff']));
        $events = $this->getJson('/api/v1/treatments/follow-up-calendar?from=2026-02-01&to=2026-03-31')
            ->assertOk()
            ->json('data.events');

        $this->assertSame(['2026-02-10', '2026-03-10', '2026-03-25'], array_column($events, 'date'));
        $this->assertSame(['past', 'due', 'scheduled'], array_column($events, 'status'));
        $this->assertTrue($events[2]['rescheduled']);
        $this->assertSame('2026-04-10', $events[2]['original_date']);
        $this->assertSame($plan->id, $events[0]['plan_id']);

        // Jan 10 is the start day, not a visit.
        $this->getJson('/api/v1/treatments/follow-up-calendar?from=2026-01-01&to=2026-01-31')
            ->assertOk()
            ->assertJsonCount(0, 'data.events');
    }

    public function test_range_is_capped(): void
    {
        Sanctum::actingAs($this->admin());

        $this->getJson('/api/v1/treatments/follow-up-calendar?from=2026-01-01&to=2026-06-01')
            ->assertUnprocessable()
            ->assertJsonValidationErrors('to');
        $this->getJson('/api/v1/treatments/follow-up-calendar?from=not-a-date&to=2026-01-31')
            ->assertUnprocessable()
            ->assertJsonValidationErrors('from');
    }

    public function test_patients_cannot_see_the_calendar(): void
    {
        Sanctum::actingAs(User::factory()->create(['role' => 'patient']));

        $this->getJson('/api/v1/treatments/follow-up-calendar?from=2026-03-01&to=2026-03-31')->assertForbidden();
    }

    private function admin(): User
    {
        return $this->adminUser ??= User::factory()->create(['role' => 'admin']);
    }

    private function plan(string $start, string $status = 'active'): TreatmentPlan
    {
        $patient = Patient::factory()->forUser(User::factory()->create(['role' => 'patient']))->create([
            'registered_by' => $this->admin()->id,
        ]);

        return TreatmentPlan::factory()->create([
            'patient_id' => $patient->id,
            'assigned_by' => $this->admin()->id,
            'status' => $status,
            'start_date' => $start,
            'expected_end_date' => '2026-07-10',
            'actual_end_date' => null,
        ]);
    }
}
