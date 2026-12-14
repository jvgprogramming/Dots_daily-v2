"use client";

/**
 * Patient Watchlist — every patient on active treatment with what needs
 * attention across the workflow (adherence risk, missed days, tablet supply,
 * follow-ups, red-flag symptoms, proof to review), most urgent first.
 * Clicking a patient opens a quick view without leaving the dashboard.
 */

import { useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { AlertTriangle, CalendarDays, Search, ShieldAlert, Video } from "lucide-react";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Input } from "@/components/ui/input";
import { Progress } from "@/components/ui/progress";
import { Skeleton } from "@/components/ui/skeleton";
import { Alert } from "@/components/ui/alert";
import { Table } from "@/components/ui/table";
import { useAutoRefresh } from "@/lib/hooks/useAutoRefresh";
import { getPatientWatchlist } from "@/lib/services/dashboard";
import type { IWatchlistPatient } from "@/lib/types";
import { PatientQuickView } from "./PatientQuickView";
import {
  DOSE_STATUS,
  FOLLOW_UP_BADGE,
  RISK_BADGE,
  SUPPLY_BADGE,
  formatShortDate,
  relativeDay,
} from "./watchlistLabels";

type Filter = "attention" | "all";

export function PatientWatchlist() {
  const [items, setItems] = useState<IWatchlistPatient[]>([]);
  const [recentDays, setRecentDays] = useState(7);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [search, setSearch] = useState("");
  const [filter, setFilter] = useState<Filter>("attention");
  const [selected, setSelected] = useState<IWatchlistPatient | null>(null);

  // Quiet: updates rows in place (used for the first load and the 30s poll).
  // A promise chain, so no state is set synchronously inside the effect.
  const refresh = () =>
    getPatientWatchlist()
      .then((res) => {
        setItems(res.data?.items ?? []);
        setRecentDays(res.data?.recent_days ?? 7);
        setError("");
      })
      .catch((err: unknown) => setError(err instanceof Error ? err.message : "Failed to load the patient watchlist"))
      .finally(() => setLoading(false));

  useEffect(() => {
    void refresh(); // load once on mount; the poll keeps it fresh
  }, []);
  useAutoRefresh(refresh);

  const attentionCount = items.filter((p) => p.needs_attention).length;

  // Next 7 days of follow-ups, from each row's next visit (no extra request).
  const week = useMemo(
    () =>
      Array.from({ length: 7 }, (_, i) => {
        const d = new Date();
        d.setDate(d.getDate() + i);
        const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
        return { key, date: d, patients: items.filter((p) => p.next_follow_up === key) };
      }),
    [items]
  );
  const weekTotal = week.reduce((n, d) => n + d.patients.length, 0);

  const visible = useMemo(() => {
    const needle = search.trim().toLowerCase();
    return items.filter(
      (p) =>
        (filter === "all" || p.needs_attention) &&
        (!needle ||
          `${p.patient_name} #${p.patient_id} ${p.health_id_number ?? ""}`.toLowerCase().includes(needle))
    );
  }, [items, search, filter]);

  const columns = [
    {
      key: "patient",
      header: "Patient",
      cell: (p: IWatchlistPatient) => (
        <div className="min-w-[160px]">
          <button
            type="button"
            onClick={(e) => {
              e.stopPropagation();
              setSelected(p);
            }}
            className="text-left font-semibold text-text-primary hover:text-primary-700 hover:underline"
          >
            {p.patient_name}
          </button>
          <p className="text-xs text-text-tertiary">{p.health_id_number ?? `#${p.patient_id}`}</p>
          {p.attention_reasons.length > 0 && (
            <p className="mt-1 line-clamp-2 text-[11px] leading-snug text-danger-text">
              {p.attention_reasons.join(" · ")}
            </p>
          )}
        </div>
      ),
    },
    {
      key: "treatment",
      header: "Treatment",
      cell: (p: IWatchlistPatient) => (
        <div className="min-w-[120px]">
          <p className="text-sm capitalize text-text-primary">{p.phase ?? "—"} phase</p>
          {p.treatment_day !== null && p.treatment_total_days ? (
            <>
              <p className="text-xs text-text-tertiary">
                Day {p.treatment_day} of {p.treatment_total_days}
              </p>
              <Progress
                value={(p.treatment_day / p.treatment_total_days) * 100}
                size="sm"
                className="mt-1 max-w-[120px]"
              />
            </>
          ) : null}
        </div>
      ),
    },
    {
      key: "adherence",
      header: "Adherence",
      cell: (p: IWatchlistPatient) => (
        <div className="space-y-1">
          <p className="text-sm font-semibold text-text-primary">
            {p.adherence_to_date === null ? "—" : `${p.adherence_to_date}%`}
          </p>
          <Badge variant={RISK_BADGE[p.risk].variant} size="sm">
            {RISK_BADGE[p.risk].label}
          </Badge>
        </div>
      ),
    },
    {
      key: "last_dose",
      header: "Last Dose",
      cell: (p: IWatchlistPatient) => {
        const status = p.last_dose_status ? DOSE_STATUS[p.last_dose_status] : null;
        return (
          <div>
            <p className="text-sm text-text-primary">{relativeDay(p.last_dose_date)}</p>
            {status && <p className={`text-xs ${status.className}`}>{status.label}</p>}
            {p.missed_days_recent > 0 && (
              <p className="text-xs text-danger-text">
                {p.missed_days_recent} missed in {recentDays}d
              </p>
            )}
          </div>
        );
      },
    },
    {
      key: "supply",
      header: "Medicine",
      cell: (p: IWatchlistPatient) => (
        <div className="space-y-1">
          {p.supply_days_remaining !== null && (
            <p className="text-sm text-text-primary">{p.supply_days_remaining}d left</p>
          )}
          <Badge variant={SUPPLY_BADGE[p.supply_status].variant} size="sm">
            {SUPPLY_BADGE[p.supply_status].label}
          </Badge>
        </div>
      ),
    },
    {
      key: "follow_up",
      header: "Follow-up",
      cell: (p: IWatchlistPatient) => (
        <div className="space-y-1">
          <p className="text-sm text-text-primary">{formatShortDate(p.next_follow_up)}</p>
          {p.next_follow_up_status !== "none" && p.next_follow_up_status !== "scheduled" && (
            <Badge variant={FOLLOW_UP_BADGE[p.next_follow_up_status].variant} size="sm">
              {FOLLOW_UP_BADGE[p.next_follow_up_status].label}
            </Badge>
          )}
        </div>
      ),
    },
    {
      key: "alerts",
      header: "Alerts",
      className: "text-right",
      cell: (p: IWatchlistPatient) => (
        <div className="flex items-center justify-end gap-2">
          {p.red_flag_symptoms_recent > 0 && (
            <span
              className="inline-flex items-center gap-1 text-xs font-medium text-danger-text"
              title={`${p.red_flag_symptoms_recent} red-flag symptom report(s) in the last ${recentDays} days`}
            >
              <ShieldAlert className="h-4 w-4" />
              {p.red_flag_symptoms_recent}
            </span>
          )}
          {p.pending_vot_reviews > 0 && (
            <span
              className="inline-flex items-center gap-1 text-xs font-medium text-info-text"
              title={`${p.pending_vot_reviews} video/photo proof(s) waiting for review`}
            >
              <Video className="h-4 w-4" />
              {p.pending_vot_reviews}
            </span>
          )}
          {p.red_flag_symptoms_recent === 0 && p.pending_vot_reviews === 0 && (
            <span className="text-xs text-text-tertiary">—</span>
          )}
        </div>
      ),
    },
  ];

  return (
    <Card>
      <CardHeader className="gap-3 sm:flex-row sm:items-start sm:justify-between">
        <div>
          <CardTitle className="flex items-center gap-2">
            Patient Watchlist
            {attentionCount > 0 && (
              <Badge variant="danger" size="sm">
                <AlertTriangle className="mr-1 h-3 w-3" />
                {attentionCount} need attention
              </Badge>
            )}
          </CardTitle>
          <CardDescription>
            Patients on active treatment, most urgent first. Click a patient for a quick view.
          </CardDescription>
        </div>
        <div className="flex flex-col gap-2 sm:flex-row sm:items-center">
          <div className="relative">
            <Search className="absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-text-tertiary" />
            <Input
              placeholder="Search patient…"
              className="h-9 pl-9 sm:w-52"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
          </div>
          <div className="inline-flex rounded-[10px] border border-border-default p-0.5" role="group">
            {(
              [
                ["attention", `Needs attention (${attentionCount})`],
                ["all", `All (${items.length})`],
              ] as const
            ).map(([key, label]) => (
              <button
                key={key}
                type="button"
                onClick={() => setFilter(key)}
                aria-pressed={filter === key}
                className={`whitespace-nowrap rounded-[8px] px-3 py-1.5 text-xs font-medium transition-colors ${
                  filter === key ? "bg-primary-100/70 text-primary-900" : "text-text-secondary hover:text-text-primary"
                }`}
              >
                {label}
              </button>
            ))}
          </div>
        </div>
      </CardHeader>
      <CardContent>
        {error && (
          <Alert variant="danger" onClose={() => setError("")} className="mb-4">
            {error}
          </Alert>
        )}
        {!loading && (
          <div className="mb-4 rounded-[12px] border border-border-light p-3">
            <div className="mb-2 flex items-center justify-between gap-2">
              <p className="flex items-center gap-1.5 text-xs font-semibold text-text-secondary">
                <CalendarDays className="h-3.5 w-3.5" />
                Follow-ups this week
                <span className="font-normal text-text-tertiary">· {weekTotal}</span>
              </p>
              <Link
                href="/treatments#follow-up-calendar"
                className="text-xs font-medium text-primary-700 hover:underline"
              >
                Open calendar →
              </Link>
            </div>
            <div className="grid grid-cols-7 gap-1.5">
              {week.map(({ key, date, patients }, i) => (
                <Link
                  key={key}
                  href="/treatments#follow-up-calendar"
                  title={patients.length ? patients.map((p) => p.patient_name).join(", ") : "No follow-ups"}
                  className={`rounded-[8px] px-1 py-1.5 text-center transition-colors ${
                    patients.length ? "bg-primary-100/70 hover:bg-primary-100" : "bg-bg-subtle hover:bg-border-light"
                  }`}
                >
                  <p className="text-[10px] uppercase text-text-tertiary">
                    {i === 0 ? "Today" : date.toLocaleDateString("en-US", { weekday: "short" })}
                  </p>
                  <p className={`text-sm font-semibold ${patients.length ? "text-primary-900" : "text-text-muted"}`}>
                    {patients.length}
                  </p>
                </Link>
              ))}
            </div>
          </div>
        )}
        {loading ? (
          <div className="space-y-3">
            {Array.from({ length: 4 }).map((_, i) => (
              <Skeleton key={i} className="h-14 w-full" />
            ))}
          </div>
        ) : (
          <Table
            columns={columns}
            data={visible}
            keyExtractor={(p) => p.patient_id}
            onRowClick={setSelected}
            emptyMessage={
              items.length === 0
                ? "No patients on active treatment."
                : filter === "attention" && !search
                  ? "Nobody needs attention right now."
                  : "No patients match your search."
            }
          />
        )}
      </CardContent>

      <PatientQuickView patient={selected} recentDays={recentDays} onClose={() => setSelected(null)} />
    </Card>
  );
}
