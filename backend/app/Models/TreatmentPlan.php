<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

#[Fillable([
    'patient_id',
    'assigned_by',
    'plan_name',
    'regimen_type',
    'regimen_type_end',
    'phase',
    'start_date',
    'expected_end_date',
    'actual_end_date',
    'status',
    'discontinuation_reason',
    'outcome',
    'outcome_date',
    'outcome_reason',
    'draft_reason',
    'notes',
    'units_per_day',
    'supply_started_on',
])]
class TreatmentPlan extends Model
{
    /** @use HasFactory<\Database\Factories\TreatmentPlanFactory> */
    use HasFactory, SoftDeletes;

    public function patient(): BelongsTo
    {
        return $this->belongsTo(Patient::class);
    }

    public function assignedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'assigned_by');
    }

    public function treatmentPlanMedications(): HasMany
    {
        return $this->hasMany(TreatmentPlanMedication::class);
    }

    public function medications(): BelongsToMany
    {
        return $this->belongsToMany(Medication::class, 'treatment_plan_medication')
            ->withPivot(['dosage', 'frequency', 'route', 'duration_weeks', 'preferred_time', 'notes'])
            ->withTimestamps();
    }

    /** FDC tablets handed to the patient, newest first. */
    public function dispensings(): HasMany
    {
        return $this->hasMany(MedicationDispensing::class)->latest();
    }

    /** True once tablets have been dispensed to the patient on this plan. */
    public function hasTrackedSupply(): bool
    {
        return $this->supply_started_on !== null;
    }

    protected function casts(): array
    {
        return [
            'units_per_day' => 'integer',
            'supply_started_on' => 'date',
            'start_date' => 'date',
            'expected_end_date' => 'date',
            'actual_end_date' => 'date',
            'outcome_date' => 'date',
        ];
    }
}
