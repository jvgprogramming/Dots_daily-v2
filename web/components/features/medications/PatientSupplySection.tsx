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
  voidDispensing,
  formatValidationErrors,
} from "@/lib/services/medications";
import type { PatientSupplyItem, PatientSupplySummary, SupplyStatus, MedicationDispensing, WeightBand } from "@/lib/types";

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

/** A dispense or refill normally covers one month. */
const REFILL_DAYS = 30;

/**
 * Tablets a day for a weight and phase — mirrors PatientSupplyService::tabletsPerDay
 * on the server (which has the final say). "To 37 kg" covers everything below 38 kg.
 */
function tabletsPerDay(bands: WeightBand[], kg: number, phase: string | null): number | null {
  if (!(kg > 0)) return null;
  for (const b of bands) {
    if (kg >= b.min_kg && (b.max_kg === null || kg < b.max_kg + 1)) {
      const n = phase === "continuation" ? b.continuation_tablets : b.intensive_tablets;
      return n > 0 ? n : null;
    }
  }
  return null;
}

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

function formatDateTime(iso: string): string {
  return new Date(iso).toLocaleString("en-US", {
    month: "short",
    day: "numeric",
    year: "numeric",
    hour: "numeric",
    minute: "2-digit",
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
  const [bands, setBands] = useState<WeightBand[]>([]);
  const [weight, setWeight] = useState("");
  const [days, setDays] = useState(REFILL_DAYS);
  const [notes, setNotes] = useState("");
  const [saving, setSaving] = useState(false);
  const [formError, setFormError] = useState("");

  // ── History modal ──
  const [historyFor, setHistoryFor] = useState<PatientSupplyItem | null>(null);
  const [history, setHistory] = useState<MedicationDispensing[]>([]);
  const [historyLoading, setHistoryLoading] = useState(false);
  // Void form, shown under the history entry being voided
  const [voidingId, setVoidingId] = useState<number | null>(null);
  const [voidReason, setVoidReason] = useState("");
  const [voidSaving, setVoidSaving] = useState(false);
  const [voidError, setVoidError] = useState("");

  const load = useCallback(async () => {
    setLoading(true);
    setError("");
    try {
      const res = await getPatientSupplies({ search, supply_status: statusFilter || undefined });
      setItems(res.data?.items ?? []);
      setSummary(res.data?.summary ?? null);
      setBands(res.data?.weight_bands ?? []);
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
    setWeight(item.weight_kg !== null ? String(item.weight_kg) : "");
    setDays(REFILL_DAYS);
    setNotes("");
    setFormError("");
  };

  const handleDispense = async () => {
    if (!dispensing) return;
    setSaving(true);
    setFormError("");
    try {
      await dispenseToPatient(dispensing.id, { weight_kg: Number(weight), days, notes: notes || undefined });
      setDispensing(null);
      await load();
    } catch (err: unknown) {
      setFormError(formatValidationErrors(err));
    } finally {
      setSaving(false);
    }
  };

  const loadHistory = (planId: number) => {
    setHistoryLoading(true);
    getDispensings(planId)
      .then((res) => setHistory(res.data ?? []))
      .catch((err: unknown) => setError(err instanceof Error ? err.message : "Failed to load history"))
      .finally(() => setHistoryLoading(false));
  };

  const openHistory = (item: PatientSupplyItem) => {
    setHistoryFor(item);
    setVoidingId(null);
    loadHistory(item.id);
  };

  const startVoid = (id: number) => {
    setVoidingId(id);
    setVoidReason("");
    setVoidError("");
  };

  const handleVoid = async () => {
    if (voidingId === null || !historyFor) return;
    setVoidSaving(true);
    setVoidError("");
    try {
      await voidDispensing(voidingId, voidReason.trim());
      setVoidingId(null);
      loadHistory(historyFor.id);
      await load();
    } catch (err: unknown) {
      setVoidError(formatValidationErrors(err));
    } finally {
      setVoidSaving(false);
    }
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
  const weightKg = Number(weight);
  const perDay = dispensing ? tabletsPerDay(bands, weightKg, dispensing.phase) : null;
  const total = perDay !== null && days > 0 ? perDay * days : 0;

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
                <label className="text-xs font-medium text-text-secondary mb-1.5 block">Patient weight *</label>
                <div className="flex items-center gap-2">
                  <Input
                    type="number"
                    min={1}
                    step="0.1"
                    placeholder="e.g. 52"
                    value={weight}
                    onChange={(e) => setWeight(e.target.value)}
                  />
                  <span className="shrink-0 text-xs text-text-tertiary">kg</span>
                </div>
                <p className="mt-1 text-[11px] text-text-tertiary">Saved to the patient&apos;s record if changed.</p>
              </div>
              <div>
                <label className="text-xs font-medium text-text-secondary mb-1.5 block">Days of supply *</label>
                <div className="flex items-center gap-2">
                  <Input type="number" min={1} value={days} onChange={(e) => setDays(Number(e.target.value))} />
                  <span className="shrink-0 text-xs text-text-tertiary">days</span>
                </div>
              </div>
              <div className="sm:col-span-2">
                <label className="text-xs font-medium text-text-secondary mb-1.5 block">Notes</label>
                <Input placeholder="Optional" value={notes} onChange={(e) => setNotes(e.target.value)} />
              </div>
            </div>

            {weight !== "" &&
              (perDay !== null ? (
                <div className="rounded-[10px] border border-border-light p-3 text-sm text-text-secondary">
                  {weightKg} kg · {dispensing.phase === "continuation" ? "continuation" : "intensive"} phase →{" "}
                  <span className="font-medium text-text-primary">{perDay} {unit}/day</span>
                  {days > 0 && (
                    <>
                      {" "}× {days} days = <span className="font-semibold text-text-primary">{total} {unit}</span>
                    </>
                  )}
                </div>
              ) : (
                <Alert variant="warning">
                  No weight band covers {weightKg} kg. Add one in Settings → Protocols → Weight-band Dosing.
                </Alert>
              ))}

            <div className="flex justify-end gap-3">
              <Button variant="outline" onClick={() => setDispensing(null)} disabled={saving}>
                Cancel
              </Button>
              <Button onClick={handleDispense} disabled={saving || total < 1}>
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
                <li key={d.id} className="py-3 first:pt-0 last:pb-0">
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0">
                      <p className={`text-sm font-medium ${d.voided_at ? "text-text-tertiary line-through" : "text-text-primary"}`}>
                        {d.type === "refill" ? "Refill" : "Initial dispense"}
                      </p>
                      <p className="text-xs text-text-tertiary">
                        {formatDateTime(d.created_at)}
                        {d.dispensed_by ? ` · by ${d.dispensed_by}` : ""}
                      </p>
                      {d.notes && <p className="mt-0.5 truncate text-xs text-text-secondary">{d.notes}</p>}
                      {d.voided_at && (
                        <p className="mt-0.5 text-xs text-danger-text">
                          Voided {formatDateTime(d.voided_at)}
                          {d.voided_by ? ` by ${d.voided_by}` : ""}: {d.void_reason}
                        </p>
                      )}
                    </div>
                    <div className="flex shrink-0 flex-col items-end gap-1">
                      <span className={`text-sm font-semibold ${d.voided_at ? "text-text-tertiary line-through" : "text-success-text"}`}>
                        +{d.quantity} tablets
                      </span>
                      {!d.voided_at && voidingId !== d.id && (
                        <button
                          type="button"
                          onClick={() => startVoid(d.id)}
                          className="text-xs font-medium text-danger-text hover:underline"
                        >
                          Void
                        </button>
                      )}
                    </div>
                  </div>

                  {voidingId === d.id && (
                    <div className="mt-3 space-y-2 rounded-[10px] border border-border-light p-3">
                      {voidError && <Alert variant="danger">{voidError}</Alert>}
                      <label className="block text-xs font-medium text-text-secondary">
                        Reason for voiding *
                      </label>
                      <Input
                        placeholder="e.g. Typed 600 instead of 60"
                        value={voidReason}
                        onChange={(e) => setVoidReason(e.target.value)}
                        autoFocus
                      />
                      <p className="text-[11px] text-text-tertiary">
                        The {d.quantity} tablets stop counting toward the patient&apos;s supply. The entry stays in the history.
                      </p>
                      <div className="flex justify-end gap-2">
                        <Button variant="outline" size="sm" onClick={() => setVoidingId(null)} disabled={voidSaving}>
                          Cancel
                        </Button>
                        <Button
                          variant="destructive"
                          size="sm"
                          onClick={handleVoid}
                          disabled={voidSaving || voidReason.trim().length < 5}
                        >
                          {voidSaving ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : "Void hand-out"}
                        </Button>
                      </div>
                    </div>
                  )}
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
