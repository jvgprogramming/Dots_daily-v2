"use client";

/**
 * Medication — how much medicine each patient on active treatment has left.
 *
 * Dispense / refill to patients, remaining supply, days left and refill dates.
 */

import { PatientSupplySection } from "@/components/features/medications/PatientSupplySection";

export default function MedicationsPage() {
  return (
    <div className="space-y-6">
      <div>
        <h1 className="page-title">Medication</h1>
        <p className="page-lede">
          Track each patient&apos;s medicine supply. Only doses logged as taken reduce what they have left.
        </p>
      </div>

      <PatientSupplySection />
    </div>
  );
}
