<?php

namespace App\Http\Controllers\API;

use App\Models\TreatmentPlan;
use App\Services\Medication\PatientSupplyService;
use App\Support\Audit;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Patient FDC tablet supply (Medication page). One row per patient on an
 * active treatment plan.
 *
 *   GET  /patient-supplies                   → every patient on active treatment + summary
 *   POST /patient-supplies/{plan}/dispense   → dispense / refill tablets to the patient
 *   GET  /patient-supplies/{plan}/dispensings → dispense & refill history
 */
class PatientSupplyController extends BaseApiController
{
    public function __construct(private PatientSupplyService $supply) {}

    public function index(Request $request): JsonResponse
    {
        $plans = TreatmentPlan::query()
            ->where('status', 'active')
            ->whereHas('patient')
            ->with('patient.user:id,name')
            ->orderByDesc('start_date')
            ->get()
            // One row per patient: their latest active plan.
            ->unique('patient_id')
            ->sortBy('patient_id')
            ->values();

        if ($search = trim((string) $request->input('search'))) {
            $needle = mb_strtolower($search);
            $plans = $plans->filter(fn (TreatmentPlan $p) => str_contains(
                mb_strtolower($this->patientName($p).' #'.$p->patient_id),
                $needle,
            ));
        }

        $snapshots = $this->supply->snapshots($plans);
        $rows = $plans->map(fn (TreatmentPlan $p) => $this->serialize($p, $snapshots[$p->id]))->values();
        $tracked = $rows->where('tracked', true);

        $statusFilter = $request->input('supply_status');

        return $this->success(data: [
            'items' => $statusFilter ? $rows->where('supply_status', $statusFilter)->values() : $rows,
            'summary' => [
                'patients_on_treatment' => $rows->count(),
                'not_dispensed' => $rows->where('tracked', false)->count(),
                'low' => $tracked->where('supply_status', PatientSupplyService::STATUS_LOW)->count(),
                'critical' => $tracked->where('supply_status', PatientSupplyService::STATUS_CRITICAL)->count(),
                'out' => $tracked->where('supply_status', PatientSupplyService::STATUS_OUT)->count(),
                'low_days' => PatientSupplyService::lowDays(),
                'critical_days' => PatientSupplyService::criticalDays(),
            ],
            // So the dispense form can preview tablets a day as the weight is typed.
            'weight_bands' => PatientSupplyService::weightBands(),
        ], message: 'Patient medicine supply retrieved successfully.');
    }

    public function dispense(Request $request, TreatmentPlan $plan): JsonResponse
    {
        // Tablets a day come from the weight band; quantity = tablets a day × days.
        $data = $request->validate([
            'weight_kg' => ['required', 'numeric', 'min:1', 'max:500'],
            'days' => ['required', 'integer', 'min:1', 'max:180'],
            'notes' => ['nullable', 'string', 'max:500'],
        ]);

        $weightBefore = $plan->patient?->weight_kg;

        $dispensing = $this->supply->dispense(
            $plan,
            (float) $data['weight_kg'],
            (int) $data['days'],
            $data['notes'] ?? null,
            $request->user(),
        );

        $plan->refresh()->load('patient.user:id,name');
        $verb = $dispensing->type === 'refill' ? 'Refilled' : 'Dispensed';

        Audit::log(
            $request,
            'medication.dispensed',
            "{$verb} {$dispensing->quantity} FDC tablets ({$plan->units_per_day}/day × {$data['days']} days, {$data['weight_kg']} kg) to {$this->patientName($plan)}",
            $dispensing,
            (float) $weightBefore !== (float) $data['weight_kg']
                ? ['changes' => ['weight_kg' => ['from' => $weightBefore, 'to' => (float) $data['weight_kg']]]]
                : [],
        );

        return $this->created(
            data: ['item' => $this->serialize($plan, $this->supply->snapshot($plan))],
            message: "{$verb} {$dispensing->quantity} tablets.",
        );
    }

    public function dispensings(TreatmentPlan $plan): JsonResponse
    {
        $rows = $plan->dispensings()->with('dispensedBy:id,name')->get()
            ->map(fn ($d) => [
                'id' => $d->id,
                'type' => $d->type,
                'quantity' => $d->quantity,
                'notes' => $d->notes,
                'dispensed_by' => $d->dispensedBy?->name,
                'created_at' => $d->created_at?->toIso8601String(),
            ]);

        return $this->success(data: $rows, message: 'Dispensing history retrieved successfully.');
    }

    /** Same fallback the monitoring and reports pages use. */
    private function patientName(TreatmentPlan $p): string
    {
        $patient = $p->patient;

        return trim(($patient?->first_name ?? '').' '.($patient?->last_name ?? ''))
            ?: ($patient?->user?->name ?? 'Unnamed patient');
    }

    private function serialize(TreatmentPlan $p, array $snapshot): array
    {
        return [
            'id' => $p->id,
            'patient_id' => $p->patient_id,
            'patient_name' => $this->patientName($p),
            'regimen' => $p->regimen_type,
            'phase' => $p->phase,
            'weight_kg' => $p->patient?->weight_kg !== null ? (float) $p->patient->weight_kg : null,
            ...$snapshot,
        ];
    }
}
