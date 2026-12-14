<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** One hand-over of FDC tablets to a patient (initial supply or refill). */
#[Fillable([
    'treatment_plan_id',
    'patient_id',
    'type',
    'quantity',
    'notes',
    'dispensed_by',
    'voided_at',
    'voided_by',
    'void_reason',
])]
class MedicationDispensing extends Model
{
    public const TYPE_INITIAL = 'initial';

    public const TYPE_REFILL = 'refill';

    public function isVoided(): bool
    {
        return $this->voided_at !== null;
    }

    /** Hand-outs that count toward the patient's supply. */
    public function scopeNotVoided($query)
    {
        return $query->whereNull('voided_at');
    }

    public function voidedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'voided_by');
    }

    public function treatmentPlan(): BelongsTo
    {
        return $this->belongsTo(TreatmentPlan::class);
    }

    public function patient(): BelongsTo
    {
        return $this->belongsTo(Patient::class);
    }

    public function dispensedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'dispensed_by');
    }

    protected function casts(): array
    {
        return ['quantity' => 'integer', 'voided_at' => 'datetime'];
    }
}
