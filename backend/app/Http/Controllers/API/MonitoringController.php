<?php

namespace App\Http\Controllers\API;

use App\Models\DailyMonitoring;
use App\Models\MedicationLog;
use App\Models\Patient;
use App\Models\SymptomLog;
use App\Support\Adherence;
use App\Support\AppSettings;
use App\Support\Symptoms;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;

/**
 * Patient-centric treatment monitoring data for the admin monitoring calendar.
 *
 * Reuses the existing data model — no new storage:
 *   TreatmentPlan   → timeline anchor (start, expected/actual end, phase, status)
 *   MedicationLog   → per-date adherence (scheduled_date, taken_at, status, notes)
 *   DailyMonitoring → per-date health status (recorded_date, vitals, notes)
 */
class MonitoringController extends BaseApiController
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'patient_id' => ['required', 'integer'],
            'from' => ['nullable', 'date'],
            'to' => ['nullable', 'date', 'required_with:from', 'after_or_equal:from'],
            'date' => ['nullable', 'date'],
        ]);

        $patient = Patient::query()
            ->visibleTo($request->user()) // non-portal roles read every patient as not found
            ->withCount([
                'treatmentPlans as active_treatments_count' => fn ($q) => $q->where('status', 'active'),
            ])
            ->findOrFail($data['patient_id']);

        // ── Timeline anchor: the treatment plan (active first, then latest) ──
        $plan = $patient->treatmentPlans()
            ->with('medications')
            ->orderByRaw("CASE WHEN status = 'active' THEN 0 ELSE 1 END")
            ->orderByDesc('start_date')
            ->first();

        // ── Date range: defaults to the current calendar month ──
        $from = isset($data['from'])
            ? CarbonImmutable::parse($data['from'])->startOfDay()
            : CarbonImmutable::now()->startOfMonth();
        $to = isset($data['to'])
            ? CarbonImmutable::parse($data['to'])->endOfDay()
            : CarbonImmutable::now()->endOfMonth();

        // ── Medication logs in range ──
        $logs = MedicationLog::query()
            ->where('patient_id', $patient->id)
            ->whereDate('scheduled_date', '>=', $from->toDateString())
            ->whereDate('scheduled_date', '<=', $to->toDateString())
            ->get();

        // ── Daily monitoring dates in range ──
        $monitoring = DailyMonitoring::where('patient_id', $patient->id)
            ->whereBetween('recorded_date', [$from->toDateString(), $to->toDateString()])
            ->orderBy('recorded_date')
            ->get();

        $monitoringByDate = $monitoring->keyBy(fn (DailyMonitoring $m) => $m->recorded_date->toDateString());

        // ── Recent patient-reported symptoms (from the mobile Symptom Monitor) ──
        // Not range-bound: a symptom_alert notification deep-links here with no
        // date, so staff should always see the latest reports.
        $symptomLogs = SymptomLog::query()
            ->where('patient_id', $patient->id)
            ->orderByDesc('recorded_date')
            ->orderByDesc('id')
            ->limit(30)
            ->get();

        // ── Selected date for the calendar detail panel ──
        $selectedDate = isset($data['date'])
            ? CarbonImmutable::parse($data['date'])->toDateString()
            : null;

        $doseDetail = null;
        if ($selectedDate !== null) {
            $doseLogs = MedicationLog::query()
                ->where('patient_id', $patient->id)
                ->whereDate('scheduled_date', $selectedDate)
                ->with(['treatmentPlanMedication.medication', 'observedBy', 'flaggedBy'])
                ->orderBy('scheduled_time')
                ->get();

            $doseDetail = $doseLogs->map(fn (MedicationLog $log) => $this->formatDoseLog($log))->values();
        }

        // ── Recent medication history for the History tab ──
        $recentHistory = MedicationLog::query()
            ->where('patient_id', $patient->id)
            ->with(['treatmentPlanMedication.medication'])
            ->orderByDesc('scheduled_date')
            ->orderByDesc('scheduled_time')
            ->orderByDesc('id')
            ->limit(15)
            ->get()
            ->map(fn (MedicationLog $log) => $this->formatDoseLog($log))
            ->values();

        // ── Calendar days: one entry for EVERY day in range ──
        // Classified exactly like the patient's app (MedicationsProvider /
        // calendar_page.dart), so the two calendars always agree:
        //   taken     — a dose was taken (late still counts as taken)
        //   review    — taken, VOT video waiting for the nurse (counts)
        //   attention — taken but held out: flagged by a nurse, or a VOT dose
        //               the nurse could not verify / whose video never arrived
        //   due       — today, nothing recorded yet: the patient still has the
        //               rest of the day, so it is neither missed nor counted
        //   missed    — a past treatment day with no dose taken (or today, once
        //               the clinic has recorded it as missed)
        //   none      — before the plan started, after it ended, or in the future
        $today = CarbonImmutable::today();
        $planStart = $plan?->start_date ? CarbonImmutable::parse($plan->start_date)->startOfDay() : null;
        $planEnd = $plan
            ? ($plan->actual_end_date ?? $plan->expected_end_date)
            : null;
        $planEnd = $planEnd ? CarbonImmutable::parse($planEnd)->startOfDay() : null;
        $todayInPlan = $planStart && $today->gte($planStart) && (! $planEnd || $today->lte($planEnd));
        // Today is still open while nothing at all is recorded for it.
        $todayOpen = $todayInPlan && ! MedicationLog::query()
            ->where('patient_id', $patient->id)
            ->whereDate('scheduled_date', $today->toDateString())
            ->exists();
        // The last day a dose is already expected: today once it has a record,
        // else yesterday — capped by the plan's end. Same rule as the app.
        $expectedUntil = $todayOpen ? $today->subDay() : $today;
        if ($planEnd && $planEnd->lt($expectedUntil)) {
            $expectedUntil = $planEnd;
        }

        $logsByDate = $logs->groupBy(fn (MedicationLog $log) => $log->scheduled_date->toDateString());

        $adherenceByDate = collect();
        for ($day = $from->startOfDay(); $day->lte($to); $day = $day->addDay()) {
            $date = $day->toDateString();
            /** @var Collection<int, MedicationLog> $dateLogs */
            $dateLogs = $logsByDate->get($date, collect());
            $doses = $dateLogs->where('status', '!=', 'missed');

            $held = $doses->contains(fn (MedicationLog $l) => $l->flagged_at !== null
                || in_array($l->verification_status, MedicationLog::HELD_VERIFICATION_STATUSES, true));
            $inReview = $doses->contains(fn (MedicationLog $l) => $l->verification_status === 'pending');
            $isMissedDay = $doses->isEmpty() && (
                $dateLogs->isNotEmpty() // recorded `missed` by the clinic/scheduler
                || ($planStart && $day->gte($planStart) && $day->lte($expectedUntil))
            );

            $status = match (true) {
                $doses->isNotEmpty() && $held => 'attention',
                $doses->isNotEmpty() && $inReview => 'review',
                $doses->isNotEmpty() => 'taken',
                $todayOpen && $day->equalTo($today) => 'due',
                $isMissedDay => 'missed',
                default => 'none',
            };

            $adherenceByDate->push([
                'date' => $date,
                'status' => $status,
                'total_doses' => $dateLogs->count(),
                'taken' => $dateLogs->where('status', 'taken')->count(),
                'missed' => $dateLogs->where('status', 'missed')->count(),
                'late' => $dateLogs->where('status', 'late')->count(),
                // Taken doses confirmed / not yet confirmed by a DOTS observer.
                'pending' => $doses->whereNull('observed_by')->count(),
                'verified' => $doses->whereNotNull('observed_by')->count(),
                'daily_monitoring_recorded' => $monitoringByDate->has($date),
            ]);
        }

        // ── Range breakdown (the visible month/week) ──
        // Same arithmetic as the app's month summary: logged days, held days,
        // and missed = scheduled days to date with no dose.
        $rangeCounts = $adherenceByDate->countBy('status');
        $rangeTaken = ($rangeCounts['taken'] ?? 0) + ($rangeCounts['review'] ?? 0);
        $rangeAttention = $rangeCounts['attention'] ?? 0;
        $rangeMissed = $rangeCounts['missed'] ?? 0;

        // ── Dose-row totals in range (kept for the detail views) ──
        $totalDoses = $logs->count();
        $takenCount = $logs->where('status', 'taken')->count();
        $missedCount = $logs->where('status', 'missed')->count();
        $lateCount = $logs->where('status', 'late')->count();
        $pendingCount = $logs
            ->whereIn('status', ['taken', 'late'])
            ->whereNull('observed_by')
            ->count();

        // ── Headline adherence: the full scheduled course ──
        // Identical to the figure the patient's app, the admin dashboard and
        // the reports show (plan start → scheduled end, days ÷ days).
        $course = Adherence::planWindowSummary([$patient->id])['summary'];
        $adherenceRate = $course['rate'];
        $scheduledDays = $course['expected'];
        $daysTaken = $course['taken'];

        // ── Adherence to date (plan start → today), for risk ──
        // The course figure counts days still ahead, so early in treatment it
        // is low by design; risk is judged on the days that have happened.
        // A still-open today (due) is not held against the patient yet.
        $toDate = ['expected' => 0, 'taken' => 0, 'rate' => null];
        if ($planStart && $planStart->lte($expectedUntil)) {
            $loggedToDate = Adherence::loggedDaySets([$patient->id], $planStart, $expectedUntil);
            $toDate = Adherence::summarize(
                Adherence::expectedDaySets([$patient->id], $planStart, $expectedUntil, $loggedToDate),
                $loggedToDate,
            );
        }
        $notRecordedDays = $rangeMissed;

        // ── Treatment progress + risk indicators ──
        // Counted like the app: both ends inclusive, today is day N.
        $progress = null;
        if ($plan) {
            $start = CarbonImmutable::parse($plan->start_date)->startOfDay();
            $expectedEnd = CarbonImmutable::parse($plan->expected_end_date)->startOfDay();
            $actualEnd = $plan->actual_end_date ? CarbonImmutable::parse($plan->actual_end_date) : null;

            // Carbon 3 diffs are signed: always measure earlier → later.
            $totalDays = max(1, (int) $start->diffInDays($expectedEnd) + 1);
            $elapsed = $today->lt($start) ? 0 : min($totalDays, (int) $start->diffInDays($today) + 1);
            $progressPct = $plan->status === 'completed' ? 100 : intdiv($elapsed * 100, $totalDays);
            $daysRemaining = $plan->status === 'completed' ? 0 : max(0, (int) $today->diffInDays($expectedEnd));

            // Risk flags — most severe first (bands from Settings → Clinical rules)
            $highBelow = AppSettings::int('clinical.risk_high_below', 80);
            $watchBelow = AppSettings::int('clinical.risk_watch_below', 90);
            $riskRate = $toDate['rate'];
            $risk = 'on_track';
            if ($plan->status === 'discontinued') {
                $risk = 'discontinued';
            } elseif ($plan->status === 'interrupted') {
                $risk = 'interrupted';
            } elseif ($plan->status === 'active' && $expectedEnd->lt($today) && $actualEnd === null) {
                $risk = 'overdue';
            } elseif ($plan->status === 'active' && $riskRate !== null && $riskRate < $highBelow) {
                $risk = 'high_risk';
            } elseif ($plan->status === 'active' && $riskRate !== null && $riskRate < $watchBelow) {
                $risk = 'watch';
            }

            $progress = [
                'start_date' => $start->toDateString(),
                'expected_end_date' => $expectedEnd->toDateString(),
                'actual_end_date' => $plan->actual_end_date?->toDateString(),
                'phase' => $plan->phase,
                'status' => $plan->status,
                'regimen_type' => $plan->regimen_type,
                'plan_name' => $plan->plan_name,
                'total_days' => $totalDays,
                'days_elapsed' => $elapsed,
                'progress_pct' => $progressPct,
                'days_remaining' => $daysRemaining,
                'approaching_end' => $plan->status === 'active' && $daysRemaining > 0 && $daysRemaining <= AppSettings::int('clinical.approaching_end_days', 14),
                'risk' => $risk,
            ];
        }

        return $this->success(data: [
            'patient' => [
                'id' => $patient->id,
                'name' => trim(($patient->first_name ?? '').' '.($patient->last_name ?? '')) ?: ($patient->user?->name ?? 'Unnamed patient'),
                'first_name' => $patient->first_name,
                'last_name' => $patient->last_name,
                'status' => $patient->status ?? 'registered',
                'active_treatments_count' => (int) $patient->active_treatments_count,
            ],
            'treatment_plan' => $plan ? [
                'id' => $plan->id,
                'plan_name' => $plan->plan_name,
                'regimen_type' => $plan->regimen_type,
                'phase' => $plan->phase,
                'status' => $plan->status,
                'start_date' => $plan->start_date?->toDateString(),
                'expected_end_date' => $plan->expected_end_date?->toDateString(),
                'actual_end_date' => $plan->actual_end_date?->toDateString(),
                'discontinuation_reason' => $plan->discontinuation_reason,
                'medications_count' => $plan->medications->count(),
                'medications' => $plan->medications->map(fn ($m) => [
                    'id' => $m->id,
                    'name' => $m->name,
                    'dosage' => $m->pivot->dosage,
                    'frequency' => $m->pivot->frequency,
                    'preferred_time' => $m->pivot->preferred_time,
                ]),
            ] : null,
            'adherence_by_date' => $adherenceByDate,
            'selected_date' => $selectedDate,
            'dose_logs' => $doseDetail ?? [],
            'recent_history' => $recentHistory,
            'monitoring_entries' => $monitoring->map(fn (DailyMonitoring $m) => [
                'id' => $m->id,
                'recorded_date' => $m->recorded_date->toDateString(),
                'weight_kg' => $m->weight_kg,
                'temperature_c' => $m->temperature_c,
                'blood_pressure_systolic' => $m->blood_pressure_systolic,
                'blood_pressure_diastolic' => $m->blood_pressure_diastolic,
                'heart_rate_bpm' => $m->heart_rate_bpm,
                'respiratory_rate' => $m->respiratory_rate,
                'oxygen_saturation' => $m->oxygen_saturation,
                'notes' => $m->notes,
            ]),
            'symptom_logs' => $symptomLogs->map(fn (SymptomLog $s) => [
                'id' => $s->id,
                'recorded_date' => $s->recorded_date->toDateString(),
                'symptom_type' => $s->symptom_type,
                'label' => Symptoms::label($s->symptom_type),
                'severity' => $s->severity,
                'red_flag' => Symptoms::isRedFlagReport($s->symptom_type, (string) $s->severity),
                'duration_hours' => $s->duration_hours,
                'notes' => $s->notes,
                'recorded_by' => $s->recorded_by,
            ])->values(),
            'summary' => [
                // Full scheduled course — the same figure as the patient's app.
                'adherence_rate' => $adherenceRate,
                // Days a dose was expected vs actually taken — the numbers behind
                // the rate, so the admin never has to guess at the denominator.
                'scheduled_days' => $scheduledDays,
                'days_taken' => $daysTaken,
                // Plan start → today: the basis for the risk banner.
                'to_date_rate' => $toDate['rate'],
                'to_date_expected' => $toDate['expected'],
                'to_date_taken' => $toDate['taken'],
                // The visible range, counted like the app's month summary.
                'range_taken_days' => $rangeTaken,
                'range_attention_days' => $rangeAttention,
                'range_missed_days' => $rangeMissed,
                'range_review_days' => $rangeCounts['review'] ?? 0,
                'today_due' => ($rangeCounts['due'] ?? 0) > 0,
                'range_rate' => Adherence::rate($rangeTaken + $rangeAttention, $rangeTaken + $rangeAttention + $rangeMissed),
                'total_doses' => $totalDoses,
                'taken' => $takenCount,
                'missed' => $missedCount,
                'late' => $lateCount,
                'verified' => $takenCount + $lateCount - $pendingCount,
                'pending' => $pendingCount,
                'not_recorded_days' => $notRecordedDays,
                'monitoring_entries_count' => $monitoring->count(),
            ],
            'progress' => $progress,
        ], message: 'Monitoring data retrieved successfully.');
    }

    /**
     * Uniform dose-log shape for the calendar detail panel (Medication,
     * Notes, and History tabs). Reads the live medication_logs rows —
     * no separate storage.
     */
    private function formatDoseLog(MedicationLog $log): array
    {
        $tpm = $log->treatmentPlanMedication;
        $medication = $tpm?->medication;

        return [
            'id' => $log->id,
            'medication_id' => $tpm?->medication_id,
            'medication_name' => $medication?->name ?? 'Unknown medication',
            'strength' => $medication?->strength,
            'dosage' => $tpm?->dosage,
            'dose_quantity' => $log->dose_quantity,
            'scheduled_date' => $log->scheduled_date?->toDateString(),
            'scheduled_time' => $log->scheduled_time,
            'taken_at' => $log->taken_at?->toIso8601String(),
            'status' => $log->status,
            'proof_status' => ($log->proof_photo || $log->proof_video_path) ? 'provided' : 'none',
            'proof_url' => $log->proof_photo_url,
            'proof_video_url' => $log->proof_video_url,
            'has_video' => $log->proof_video_path !== null,
            'patient_notes' => $log->notes,
            'plan_medication_notes' => $tpm?->notes,
            'observed_by_name' => $log->observedBy?->name,
            'flagged' => $log->flagged,
            'flag_reason' => $log->flag_reason,
            'verification_status' => $log->verification_status,
            'flagged_by_name' => $log->flaggedBy?->name,
        ];
    }
}
