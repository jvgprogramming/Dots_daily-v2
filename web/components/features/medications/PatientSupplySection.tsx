"use client";

/**
 * Patient Supply — how much medicine each patient on an active treatment plan
 * has left at home.
 *
 * Dispensing records what the patient was handed. After that, only doses the
 * patient logs as taken reduce what they have left; missed doses never do.
 */

import { useCallback, useEffect, useState } from "react";
import { Users, PackageX, AlertTriangle, XCircle, Search, Loader2, History, PackagePlus } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Badge } from "@/components/ui/badge";
import { Alert } from "@/components/ui/alert";
import { Modal } from "@/components/ui/modal";
import { Table } from "@/components/ui/table";
import {
  getPatientSupplies,
  dispenseToPatient,
  getDispensings,
  formatValidationErrors,
} from "@/lib/services/medications";
import type { PatientSupplyItem, PatientSupplySummary, SupplyStatus, MedicationDispensing } from "@/lib/types";

function SummaryCard({
  icon: Icon,
  label,
  value,
  tone = "default",
}: {
  icon: React.ElementType;
  label: string;
  value: number | string;
  tone?: "default" | "success" | "warning" | "danger";
}) {
  const tones = {
    default: "text-text-primary",
    success: "text-success-text",
    warning: "text-warning-text",
    danger: "text-danger-text",
  };
  return (
    <div className="stat-card">
      <div className="stat-card__head">
        <p className="stat-card__label">{label}</p>
        <span className="stat-indicator" data-live="true">
          <Icon className="h-4 w-4" strokeWidth={1.75} />
        </span>
      </div>
      <p className={`stat-card__value stat-card__value--sm ${tones[tone]}`}>{value}</p>
    </div>
  );
}

const SUPPLY_BADGES: Record<SupplyStatus, { label: string; variant: "success" | "warning" | "danger" | "default" }> = {
  untracked: { label: "Not dispensed", variant: "default" },
  sufficient: { label: "Sufficient", variant: "success" },
  low: { label: "Low supply", variant: "warning" },
  critical: { label: "Critical", variant: "danger" },
  out: { label: "Out of medicine", variant: "danger" },
};

const selectClass =
  "flex h-10 w-full rounded-[10px] border border-border-default bg-bg-card px-4 py-2 text-sm text-text-primary transition-all duration-200 hover:border-border-strong focus:outline-none focus:ring-2 focus:ring-primary-400/25 focus:border-primary-500";

function formatDate(iso: string | null): string {
  if (!iso) return "—";
  return new Date(iso + (iso.length === 10 ? "T00:00:00" : "")).toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
    year: "numeric",
  });
}

export function PatientSupplySection() {
  const [items, setItems] = useState<PatientSupplyItem[]>([]);
  const [summary, setSummary] = useState<PatientSupplySummary | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [searchInput, setSearchInput] = useState("");
  const [search, setSearch] = useState("");
  const [statusFilter, setStatusFilter] = useState<"" | SupplyStatus>("");

  // ── Dispense modal ──
  const [dispensing, setDispensing] = useState<PatientSupplyItem | null>(null);
  const [qty, setQty] = useState(0);
  const [perDay, setPerDay] = useState(1);
  const [notes, setNotes] = useState("");
  const [saving, setSaving] = useState(false);
  const [formError, setFormError] = useState("");

  // ── History modal ──
  const [historyFor, setHistoryFor] = useState<PatientSupplyItem | null>(null);
  const [history, setHistory] = useState<MedicationDispensing[]>([]);
  const [historyLoading, setHistoryLoading] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const res = await getPatientSupplies({ search, supply_status: statusFilter || undefined });
      setItems(res.data?.items ?? []);
      setSummary(res.data?.summary ?? null);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : "Failed to load patient supply");
    } finally {
      setLoading(false);
    }
  }, [search, statusFilter]);

  useEffect(() => {
    load();
  }, [load]);

  useEffect(() => {
    const t = setTimeout(() => setSearch(searchInput), 300);
    return () => clearTimeout(t);
  }, [searchInput]);

  const openDispense = (item: PatientSupplyItem) => {
    setDispensing(item);
    setPerDay(item.units_per_day ?? 1);
    setQty(0);
    setNotes("");
    setFormError("");
  };

  const handleDispense = async () => {
    if (!dispensing) return;
    setSaving(true);
    setFormError("");
    try {
      await dispenseToPatient(dispensing.id, { quantity: qty, units_per_day: perDay, notes: notes || undefined });
      setDispensing(null);
      await load();
    } catch (err: unknown) {
      setFormError(formatValidationErrors(err));
    } finally {
      setSaving(false);
    }
  };

  const openHistory = (item: PatientSupplyItem) => {
    setHistoryFor(item);
    setHistoryLoading(true);
    getDispensings(item.id)
      .then((res) => setHistory(res.data ?? []))
      .catch((err: unknown) => setError(err instanceof Error ? err.message : "Failed to load history"))
      .finally(() => setHistoryLoading(false));
  };

  const columns = [
    {
      key: "patient",
      header: "Patient",
      cell: (s: PatientSupplyItem) => (
        <div>
          <p className="font-medium text-text-primary">{s.patient_name}</p>
          <p className="text-xs text-text-tertiary">#{s.patient_id}</p>
        </div>
      ),
    },
    {
      key: "dose",
      header: "Daily Dose",
      cell: (s: PatientSupplyItem) => (
        <div>
          <p className="text-text-primary">{s.units_per_day ? `${s.units_per_day} tablets/day` : "—"}</p>
          {s.phase && <p className="text-xs capitalize text-text-tertiary">{s.phase} phase</p>}
        </div>
      ),
    },
    {
      key: "remaining",
      header: "Remaining",
      cell: (s: PatientSupplyItem) =>
        s.tracked ? (
          <div>
            <p className={s.supply_status === "out" ? "font-medium text-danger-text" : ""}>
              {s.remaining} tablets
            </p>
            <p className="text-xs text-text-tertiary">of {s.total_dispensed} dispensed</p>
          </div>
        ) : (
          <span className="text-text-tertiary">—</span>
        ),
    },
    {
      key: "days",
      header: "Days Left",
      cell: (s: PatientSupplyItem) => <span>{s.tracked ? `${s.days_remaining}d` : "—"}</span>,
    },
    {
      key: "run_out",
      header: "Refill By",
      cell: (s: PatientSupplyItem) => <span>{s.tracked ? formatDate(s.run_out_date) : "—"}</span>,
    },
    {
      key: "status",
      header: "Status",
      cell: (s: PatientSupplyItem) => {
        const cfg = SUPPLY_BADGES[s.supply_status];
        return (
          <Badge variant={cfg.variant} size="sm">
            {cfg.label}
          </Badge>
        );
      },
    },
    {
      key: "actions",
      header: "",
      className: "text-right",
      cell: (s: PatientSupplyItem) => (
        <div className="flex items-center justify-end gap-1">
          {s.tracked && (
            <button
              type="button"
              onClick={() => openHistory(s)}
              className="rounded-[6px] p-1.5 text-text-tertiary transition-colors hover:bg-bg-subtle hover:text-text-primary"
              aria-label={`Dispensing history for ${s.patient_name}`}
            >
              <History className="h-4 w-4" />
            </button>
          )}
          <Button variant="outline" size="sm" onClick={() => openDispense(s)}>
            <PackagePlus className="h-3.5 w-3.5" />
            {s.tracked ? "Refill" : "Dispense"}
          </Button>
        </div>
      ),
    },
  ];

  const unit = "tablets";
  const daysCovered = perDay > 0 ? Math.floor(qty / perDay) : 0;

  return (
    <section className="space-y-4">
      {error && <Alert variant="danger" onClose={() => setError("")}>{error}</Alert>}

      <div className="grid gap-3 sm:grid-cols-2 sm:gap-4 lg:grid-cols-3 xl:grid-cols-5">
        <SummaryCard icon={Users} label="Patients on Treatment" value={summary?.patients_on_treatment ?? "—"} />
        <SummaryCard icon={PackageX} label="Not Yet Dispensed" value={summary?.not_dispensed ?? "—"} />
        <SummaryCard
          icon={AlertTriangle}
          label={`Low Supply (≤${summary?.low_days ?? 7}d)`}
          value={summary?.low ?? "—"}
          tone="warning"
        />
        <SummaryCard
          icon={AlertTriangle}
          label={`Critical (≤${summary?.critical_days ?? 3}d)`}
          value={summary?.critical ?? "—"}
          tone="danger"
        />
        <SummaryCard icon={XCircle} label="Out of Medicine" value={summary?.out ?? "—"} tone="danger" />
      </div>

      <div className="flex flex-col gap-3 sm:flex-row sm:items-center">
        <div className="relative flex-1 max-w-md">
          <Search className="absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-text-tertiary" />
          <Input
            placeholder="Search by patient name or ID…"
            className="pl-9 h-9"
            value={searchInput}
            onChange={(e) => setSearchInput(e.target.value)}
          />
        </div>
        <select
          className={`${selectClass} sm:w-48`}
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value as "" | SupplyStatus)}
        >
          <option value="">All supply statuses</option>
          {(Object.keys(SUPPLY_BADGES) as SupplyStatus[]).map((k) => (
            <option key={k} value={k}>
              {SUPPLY_BADGES[k].label}
            </option>
          ))}
        </select>
      </div>

      {loading ? (
        <div className="flex h-40 items-center justify-center">
          <Loader2 className="h-6 w-6 animate-spin text-primary-600" />
        </div>
      ) : (
        <Table
          columns={columns}
          data={items}
          keyExtractor={(s) => s.id}
          emptyMessage="No patients on an active treatment plan."
        />
      )}

      {/* ── Dispense / refill modal ── */}
      <Modal
        open={dispensing !== null}
        onClose={() => !saving && setDispensing(null)}
        title={dispensing?.tracked ? "Refill Tablets" : "Dispense Tablets"}
        description={dispensing ? `${dispensing.patient_name} · 4-in-1 FDC tablets` : undefined}
      >
        {dispensing && (
          <div className="space-y-5">
            {formError && <Alert variant="danger">{formError}</Alert>}

            {dispensing.tracked && (
              <div className="rounded-[10px] bg-bg-subtle p-3 text-sm text-text-secondary">
                Patient has <span className="font-medium text-text-primary">{dispensing.remaining} {unit}</span> left
                ({dispensing.days_remaining} days).
              </div>
            )}

            <div className="grid gap-4 sm:grid-cols-2">
              <div>
                <label className="text-xs font-medium text-text-secondary mb-1.5 block">Quantity to dispense *</label>
                <div className="flex items-center gap-2">
                  <Input type="number" min={1} value={qty} onChange={(e) => setQty(Number(e.target.value))} />
                  <span className="shrink-0 text-xs text-text-tertiary">{unit}</span>
                </div>
              </div>
              <div>
                <label className="text-xs font-medium text-text-secondary mb-1.5 block">Tablets per day *</label>
                <div className="flex items-center gap-2">
                  <Input type="number" min={1} value={perDay} onChange={(e) => setPerDay(Number(e.target.value))} />
                  <span className="shrink-0 text-xs text-text-tertiary">{unit}/day</span>
                </div>
              </div>
              <div className="sm:col-span-2">
                <label className="text-xs font-medium text-text-secondary mb-1.5 block">Notes</label>
                <Input placeholder="Optional" value={notes} onChange={(e) => setNotes(e.target.value)} />
              </div>
            </div>

            {qty > 0 && (
              <p className="text-xs text-text-tertiary">
                Adds about {daysCovered} days of supply.
              </p>
            )}

            <div className="flex justify-end gap-3">
              <Button variant="outline" onClick={() => setDispensing(null)} disabled={saving}>
                Cancel
              </Button>
              <Button onClick={handleDispense} disabled={saving || qty < 1 || perDay < 1}>
                {saving ? (
                  <>
                    <Loader2 className="h-4 w-4 animate-spin" />
                    Saving…
                  </>
                ) : dispensing.tracked ? (
                  "Record Refill"
                ) : (
                  "Dispense"
                )}
              </Button>
            </div>
          </div>
        )}
      </Modal>

      {/* ── Dispensing history modal ── */}
      <Modal
        open={historyFor !== null}
        onClose={() => setHistoryFor(null)}
        title="Dispensing History"
        description={historyFor ? `${historyFor.patient_name} · 4-in-1 FDC tablets` : undefined}
      >
        <div className="space-y-4">
          {historyLoading ? (
            <div className="flex h-32 items-center justify-center">
              <Loader2 className="h-6 w-6 animate-spin text-primary-600" />
            </div>
          ) : history.length === 0 ? (
            <p className="py-8 text-center text-sm text-text-tertiary">Nothing dispensed yet.</p>
          ) : (
            <ul className="max-h-80 divide-y divide-border-light overflow-y-auto">
              {history.map((d) => (
                <li key={d.id} className="flex items-start justify-between gap-3 py-3 first:pt-0 last:pb-0">
                  <div className="min-w-0">
                    <p className="text-sm font-medium text-text-primary">
                      {d.type === "refill" ? "Refill" : "Initial dispense"}
                    </p>
                    <p className="text-xs text-text-tertiary">
                      {new Date(d.created_at).toLocaleString("en-US", {
                        month: "short",
                        day: "numeric",
                        year: "numeric",
                        hour: "numeric",
                        minute: "2-digit",
                      })}
                      {d.dispensed_by ? ` · by ${d.dispensed_by}` : ""}
                    </p>
                    {d.notes && <p className="mt-0.5 truncate text-xs text-text-secondary">{d.notes}</p>}
                  </div>
                  <span className="text-sm font-semibold text-success-text">
                    +{d.quantity} tablets
                  </span>
                </li>
              ))}
            </ul>
          )}
          <div className="flex justify-end">
            <Button variant="outline" onClick={() => setHistoryFor(null)}>Close</Button>
          </div>
        </div>
      </Modal>
    </section>
  );
}
