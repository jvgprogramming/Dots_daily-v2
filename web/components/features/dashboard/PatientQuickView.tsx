"use client";

/**
 * Quick view of one watchlist patient: the important points from every part
 * of the clinical workflow on one screen, with links to the full pages.
 *
 * The watchlist row already carries the headline figures; the details
 * (progress, the last two weeks of doses, symptoms, vitals) come from the
 * existing Monitoring endpoint, so nothing is computed twice.
 */

import { useEffect, useState } from "react";
import Link from "next/link";
import {
  Activity,
  AlertTriangle,
  CalendarClock,
  ExternalLink,
  HeartPulse,
  Loader2,
  Package,
  ShieldAlert,
  Stethoscope,
} from "lucide-react";
import { Modal } from "@/components/ui/modal";
import { Badge } from "@/components/ui/badge";
import { Progress } from "@/components/ui/progress";
import { Alert } from "@/components/ui/alert";
import { buttonVariants } from "@/components/ui/button";
import { getPatientMonitoring } from "@/lib/services/monitoring";
import type { AdherenceDay, IWatchlistPatient, PatientMonitoringData } from "@/lib/types";
import {
  DOSE_STATUS,
  FOLLOW_UP_BADGE,
  RISK_BADGE,
  SUPPLY_BADGE,
  formatShortDate,
  relativeDay,
} from "./watchlistLabels";

/** Days shown in the dose strip. */
const STRIP_DAYS = 14;

const DAY_CELL: Record<AdherenceDay["status"], { className: string; label: string }> = {
  taken: { className: "bg-success", label: "Taken" },
  review: { className: "bg-primary-300", label: "Proof in review" },
  attention: { className: "bg-warning", label: "Held (flagged / proof not accepted)" },
  due: { className: "border border-dashed border-border-strong bg-bg-card", label: "Due today" },
  missed: { className: "bg-danger", label: "Missed" },
  none: { className: "bg-bg-subtle", label: "No dose expected" },
};

function isoDate(d: Date): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

function fmt(v: string | number | null | undefined, unit = ""): string {
  return v === null || v === undefined || v === "" ? "—" : `${v}${unit}`;
}

function Section({ icon: Icon, title, children }: { icon: React.ElementType; title: string; children: React.ReactNode }) {
  return (
    <section className="rounded-[12px] border border-border-light p-4">
      <h3 className="mb-3 flex items-center gap-2 text-xs font-semibold uppercase tracking-wide text-text-tertiary">
        <Icon className="h-3.5 w-3.5" />
        {title}
      </h3>
      {children}
    </section>
  );
}

function Fact({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div>
      <p className="text-[11px] text-text-tertiary">{label}</p>
      <div className="text-sm font-medium text-text-primary">{children}</div>
    </div>
  );
}

export function PatientQuickView({
  patient,
  recentDays,
  onClose,
}: {
  patient: IWatchlistPatient | null;
  recentDays: number;
  onClose: () => void;
}) {
  return (
    <Modal
      open={patient !== null}
      onClose={onClose}
      size="xl"
      title={patient?.patient_name}
      description={
        patient
          ? `${patient.health_id_number ?? `Patient #${patient.patient_id}`} · ${patient.regimen_type ?? "Regimen not set"}`
          : undefined
      }
    >
      {/* Keyed so each patient starts with fresh state (and a fresh fetch). */}
      {patient && <QuickViewBody key={patient.patient_id} patient={patient} recentDays={recentDays} />}
    </Modal>
  );
}

function QuickViewBody({ patient: p, recentDays }: { patient: IWatchlistPatient; recentDays: number }) {
  const [data, setData] = useState<PatientMonitoringData | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  useEffect(() => {
    let cancelled = false;
    const to = new Date();
    const from = new Date();
    from.setDate(to.getDate() - (STRIP_DAYS - 1));

    getPatientMonitoring({ patient_id: p.patient_id, from: isoDate(from), to: isoDate(to) })
      .then((res) => !cancelled && setData(res.data ?? null))
      .catch((err: unknown) => !cancelled && setError(err instanceof Error ? err.message : "Failed to load details"))
      .finally(() => !cancelled && setLoading(false));

    return () => {
      cancelled = true;
    };
  }, [p.patient_id]);

  const progress = data?.progress ?? null;
  const vitals = data?.monitoring_entries.at(-1) ?? null;
  const symptoms = data?.symptom_logs.slice(0, 5) ?? [];
  const lastDose = p.last_dose_status ? DOSE_STATUS[p.last_dose_status] : null;

  return (
    <div className="space-y-4">
      {/* ── Headline ── */}
      <div className="flex flex-wrap items-center gap-2">
        <Badge variant={RISK_BADGE[p.risk].variant}>{RISK_BADGE[p.risk].label}</Badge>
        <Badge variant="outline" className="capitalize">
          {p.phase ?? "—"} phase
        </Badge>
        {p.treatment_day !== null && p.treatment_total_days && (
          <Badge variant="outline">
            Day {p.treatment_day} of {p.treatment_total_days}
          </Badge>
        )}
      </div>

      {p.attention_reasons.length > 0 && (
        <Alert variant="warning">
          <span className="flex items-start gap-2">
            <AlertTriangle className="mt-0.5 h-4 w-4 shrink-0" />
            <span>
              <span className="font-medium">Needs attention:</span> {p.attention_reasons.join(" · ")}
            </span>
          </span>
        </Alert>
      )}

      {error && <Alert variant="danger">{error}</Alert>}

      <div className="grid gap-4 md:grid-cols-2">
        {/* ── Treatment ── */}
        <Section icon={Stethoscope} title="Treatment">
          {loading ? (
            <Loader2 className="h-5 w-5 animate-spin text-primary-600" />
          ) : progress ? (
            <div className="space-y-3">
              <Progress
                value={progress.progress_pct}
                variant={p.risk === "high_risk" || p.risk === "overdue" ? "danger" : p.risk === "watch" ? "warning" : "default"}
                showLabel
              />
              <div className="grid grid-cols-2 gap-3">
                <Fact label="Started">{formatShortDate(progress.start_date)}</Fact>
                <Fact label="Expected end">{formatShortDate(progress.expected_end_date)}</Fact>
                <Fact label="Days remaining">{progress.days_remaining}</Fact>
                <Fact label="Regimen">{progress.regimen_type ?? "—"}</Fact>
              </div>
            </div>
          ) : (
            <p className="text-sm text-text-tertiary">No treatment plan.</p>
          )}
        </Section>

        {/* ── Adherence ── */}
        <Section icon={Activity} title="Adherence">
          <div className="grid grid-cols-3 gap-3">
            <Fact label="So far">{p.adherence_to_date === null ? "—" : `${p.adherence_to_date}%`}</Fact>
            <Fact label="Full course">
              {loading ? "…" : data?.summary.adherence_rate == null ? "—" : `${data.summary.adherence_rate}%`}
            </Fact>
            <Fact label={`Missed (${recentDays}d)`}>
              <span className={p.missed_days_recent > 0 ? "text-danger-text" : ""}>{p.missed_days_recent}</span>
            </Fact>
          </div>
          <p className="mt-3 text-[11px] text-text-tertiary">
            Last dose: {relativeDay(p.last_dose_date)}
            {lastDose && <span className={`ml-1 ${lastDose.className}`}>({lastDose.label})</span>}
          </p>
          {data && (
            <div className="mt-2">
              <div className="flex gap-1" aria-label={`Doses over the last ${STRIP_DAYS} days`}>
                {data.adherence_by_date.map((d) => (
                  <span
                    key={d.date}
                    title={`${formatShortDate(d.date)}: ${DAY_CELL[d.status].label}`}
                    className={`h-5 flex-1 rounded-[4px] ${DAY_CELL[d.status].className}`}
                  />
                ))}
              </div>
              <div className="mt-1 flex justify-between text-[10px] text-text-tertiary">
                <span>{STRIP_DAYS} days ago</span>
                <span>Today</span>
              </div>
            </div>
          )}
        </Section>

        {/* ── Medicine supply ── */}
        <Section icon={Package} title="Medicine supply">
          <div className="grid grid-cols-3 gap-3">
            <Fact label="Status">
              <Badge variant={SUPPLY_BADGE[p.supply_status].variant} size="sm">
                {SUPPLY_BADGE[p.supply_status].label}
              </Badge>
            </Fact>
            <Fact label="Tablets left">{fmt(p.supply_remaining)}</Fact>
            <Fact label="Refill by">
              {p.supply_run_out_date ? formatShortDate(p.supply_run_out_date) : "—"}
            </Fact>
          </div>
        </Section>

        {/* ── Follow-up & proof ── */}
        <Section icon={CalendarClock} title="Follow-up & proof review">
          <div className="grid grid-cols-2 gap-3">
            <Fact label="Next follow-up">
              <span className="flex flex-wrap items-center gap-1.5">
                {formatShortDate(p.next_follow_up)}
                {p.next_follow_up_status !== "none" && (
                  <Badge variant={FOLLOW_UP_BADGE[p.next_follow_up_status].variant} size="sm">
                    {FOLLOW_UP_BADGE[p.next_follow_up_status].label}
                  </Badge>
                )}
              </span>
            </Fact>
            <Fact label="Proofs to review">
              <span className={p.pending_vot_reviews > 0 ? "text-info-text" : ""}>{p.pending_vot_reviews}</span>
            </Fact>
          </div>
        </Section>

        {/* ── Symptoms ── */}
        <Section icon={ShieldAlert} title="Recent symptoms">
          {loading ? (
            <Loader2 className="h-5 w-5 animate-spin text-primary-600" />
          ) : symptoms.length === 0 ? (
            <p className="text-sm text-text-tertiary">No symptoms reported.</p>
          ) : (
            <ul className="space-y-2">
              {symptoms.map((s) => (
                <li key={s.id} className="flex items-center justify-between gap-2 text-sm">
                  <span className={s.red_flag ? "font-medium text-danger-text" : "text-text-primary"}>
                    {s.label ?? s.symptom_type}
                  </span>
                  <span className="flex shrink-0 items-center gap-1.5">
                    {s.red_flag && (
                      <Badge variant="danger" size="sm">
                        Red flag
                      </Badge>
                    )}
                    <span className="text-xs capitalize text-text-tertiary">
                      {s.severity} · {formatShortDate(s.recorded_date)}
                    </span>
                  </span>
                </li>
              ))}
            </ul>
          )}
        </Section>

        {/* ── Vitals ── */}
        <Section icon={HeartPulse} title={`Latest vitals (last ${STRIP_DAYS} days)`}>
          {loading ? (
            <Loader2 className="h-5 w-5 animate-spin text-primary-600" />
          ) : vitals ? (
            <div className="grid grid-cols-3 gap-3">
              <Fact label="Weight">{fmt(vitals.weight_kg, " kg")}</Fact>
              <Fact label="Temp">{fmt(vitals.temperature_c, " °C")}</Fact>
              <Fact label="SpO₂">{fmt(vitals.oxygen_saturation, "%")}</Fact>
              <Fact label="BP">
                {vitals.blood_pressure_systolic && vitals.blood_pressure_diastolic
                  ? `${vitals.blood_pressure_systolic}/${vitals.blood_pressure_diastolic}`
                  : "—"}
              </Fact>
              <Fact label="Heart rate">{fmt(vitals.heart_rate_bpm, " bpm")}</Fact>
              <Fact label="Recorded">{formatShortDate(vitals.recorded_date)}</Fact>
            </div>
          ) : (
            <p className="text-sm text-text-tertiary">No vitals recorded.</p>
          )}
        </Section>
      </div>

      {/* ── Go deeper ── */}
      <div className="flex flex-wrap justify-end gap-2 border-t border-border-light pt-4">
        <Link href={`/patients?q=${encodeURIComponent(p.patient_name)}`} className={buttonVariants({ variant: "outline", size: "sm" })}>
          Patient record
        </Link>
        <Link href="/medications" className={buttonVariants({ variant: "outline", size: "sm" })}>
          Medicine supply
        </Link>
        <Link href={`/monitoring?patient=${p.patient_id}`} className={buttonVariants({ size: "sm" })}>
          Open in Monitoring
          <ExternalLink className="h-3.5 w-3.5" />
        </Link>
      </div>
    </div>
  );
}
