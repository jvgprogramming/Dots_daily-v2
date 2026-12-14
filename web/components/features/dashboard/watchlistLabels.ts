import type { IWatchlistPatient, MonitoringRisk, SupplyStatus } from "@/lib/types";

type BadgeVariant = "success" | "warning" | "danger" | "default" | "info" | "outline";

/** Short risk labels for the watchlist (Monitoring shows the long form). */
export const RISK_BADGE: Record<MonitoringRisk, { label: string; variant: BadgeVariant }> = {
  on_track: { label: "On track", variant: "success" },
  watch: { label: "Watch", variant: "warning" },
  high_risk: { label: "High risk", variant: "danger" },
  overdue: { label: "Overdue", variant: "danger" },
  interrupted: { label: "Interrupted", variant: "warning" },
  discontinued: { label: "Discontinued", variant: "default" },
};

export const SUPPLY_BADGE: Record<SupplyStatus, { label: string; variant: BadgeVariant }> = {
  untracked: { label: "Not dispensed", variant: "default" },
  sufficient: { label: "Sufficient", variant: "success" },
  low: { label: "Low", variant: "warning" },
  critical: { label: "Critical", variant: "danger" },
  out: { label: "Out", variant: "danger" },
};

export const FOLLOW_UP_BADGE: Record<IWatchlistPatient["next_follow_up_status"], { label: string; variant: BadgeVariant }> = {
  overdue: { label: "Overdue", variant: "danger" },
  due: { label: "Due soon", variant: "warning" },
  scheduled: { label: "Scheduled", variant: "outline" },
  none: { label: "None", variant: "default" },
};

/** Last-dose status as staff read it; held doses are taken but not yet accepted. */
export const DOSE_STATUS: Record<string, { label: string; className: string }> = {
  taken: { label: "Taken", className: "text-success-text" },
  late: { label: "Late", className: "text-warning-text" },
  missed: { label: "Missed", className: "text-danger-text" },
  skipped: { label: "Skipped", className: "text-danger-text" },
  flagged: { label: "Flagged", className: "text-warning-text" },
  unverified: { label: "Proof pending", className: "text-warning-text" },
};

export function formatShortDate(iso: string | null): string {
  if (!iso) return "—";
  return new Date(iso + (iso.length === 10 ? "T00:00:00" : "")).toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
  });
}

/** Whole days from today to `iso` (negative = in the past). */
export function daysFromToday(iso: string): number {
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  return Math.round((new Date(iso + "T00:00:00").getTime() - today.getTime()) / 86_400_000);
}

export function relativeDay(iso: string | null): string {
  if (!iso) return "Never";
  const d = daysFromToday(iso);
  if (d === 0) return "Today";
  if (d === -1) return "Yesterday";
  if (d < 0) return `${-d} days ago`;
  return d === 1 ? "Tomorrow" : `In ${d} days`;
}
