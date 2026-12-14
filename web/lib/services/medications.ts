import { api, ApiError } from "./api";
import type {
  ApiResponse,
  PatientSupplyItem,
  PatientSupplySummary,
  MedicationDispensing,
  WeightBand,
} from "@/lib/types";

/**
 * Flatten a Laravel validation error response into
 * "Field: message" lines for inline form display.
 */
export function formatValidationErrors(err: unknown): string {
  if (err instanceof ApiError && err.errors) {
    return Object.entries(err.errors)
      .map(([field, messages]) => `${field.replaceAll("_", " ")}: ${messages.join(" ")}`)
      .join("\n");
  }
  if (err instanceof Error) return err.message;
  return "Something went wrong";
}

// ─── Patient medicine supply ───

/** Every patient on active treatment, with how many FDC tablets they have left. */
export async function getPatientSupplies(params?: {
  search?: string;
  supply_status?: string;
}): Promise<ApiResponse<{ items: PatientSupplyItem[]; summary: PatientSupplySummary; weight_bands: WeightBand[] }>> {
  const searchParams: Record<string, string> = {};
  if (params?.search) searchParams.search = params.search;
  if (params?.supply_status) searchParams.supply_status = params.supply_status;
  return api.get("/patient-supplies", {
    params: Object.keys(searchParams).length > 0 ? searchParams : undefined,
  });
}

/** Dispense or refill FDC tablets: tablets a day come from the weight band, quantity = tablets a day × days. */
export async function dispenseToPatient(
  planId: number,
  payload: { weight_kg: number; days: number; notes?: string }
): Promise<ApiResponse<{ item: PatientSupplyItem }>> {
  return api.post(`/patient-supplies/${planId}/dispense`, payload);
}

/** Dispense & refill history for one patient's plan. */
export async function getDispensings(planId: number): Promise<ApiResponse<MedicationDispensing[]>> {
  return api.get(`/patient-supplies/${planId}/dispensings`);
}

/** Void a hand-out entered by mistake (kept in the history, no longer counted). */
export async function voidDispensing(
  dispensingId: number,
  reason: string
): Promise<ApiResponse<{ item: PatientSupplyItem }>> {
  return api.post(`/patient-supplies/dispensings/${dispensingId}/void`, { reason });
}
