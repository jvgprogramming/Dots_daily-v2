<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Per-patient medicine supply, tracked on the patient's treatment plan.
     * The facility dispenses one 4-in-1 FDC tablet, so the supply is a single
     * tablet count per patient, not one per drug.
     *
     *  - `units_per_day`     FDC tablets the patient takes a day (weight band)
     *  - `supply_started_on` first dispense date; doses before it are not counted
     *
     * `medication_dispensings` is the dispense/refill history. The remaining
     * supply is derived:
     *   sum(dispensed) − units_per_day × days logged taken/late since supply_started_on
     * so only doses actually logged as taken reduce it.
     */
    public function up(): void
    {
        // Idempotent: a partial earlier run can be re-run safely.
        if (! Schema::hasColumn('treatment_plans', 'units_per_day')) {
            Schema::table('treatment_plans', function (Blueprint $table) {
                $table->unsignedSmallInteger('units_per_day')->nullable();
            });
        }
        if (! Schema::hasColumn('treatment_plans', 'supply_started_on')) {
            Schema::table('treatment_plans', function (Blueprint $table) {
                $table->date('supply_started_on')->nullable();
            });
        }

        if (! Schema::hasTable('medication_dispensings')) {
            Schema::create('medication_dispensings', function (Blueprint $table) {
                $table->id();
                $table->foreignId('treatment_plan_id')->constrained()->cascadeOnDelete();
                $table->foreignId('patient_id')->constrained()->cascadeOnDelete();
                // initial | refill
                $table->string('type', 20);
                $table->unsignedInteger('quantity');
                $table->text('notes')->nullable();
                $table->foreignId('dispensed_by')->nullable()->constrained('users')->nullOnDelete();
                $table->timestamps();
            });
        }

        // Short names: MySQL caps identifiers at 64 characters.
        $existing = collect(Schema::getIndexes('medication_dispensings'))->pluck('name');
        Schema::table('medication_dispensings', function (Blueprint $table) use ($existing) {
            if (! $existing->contains('med_dispensings_plan_created_idx')) {
                $table->index(['treatment_plan_id', 'created_at'], 'med_dispensings_plan_created_idx');
            }
            if (! $existing->contains('med_dispensings_patient_idx')) {
                $table->index('patient_id', 'med_dispensings_patient_idx');
            }
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('medication_dispensings');

        Schema::table('treatment_plans', function (Blueprint $table) {
            $table->dropColumn(['units_per_day', 'supply_started_on']);
        });
    }
};
