"use client";

/**
 * Follow-up calendar — every active patient's follow-up visits in a month
 * grid. Click a day to see who is due and reschedule a visit.
 *
 * Dates come from the same server logic as the Follow-up Schedule list and
 * the patient's app (App\Support\FollowUps), reschedules included.
 */

import { useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { ChevronLeft, ChevronRight, Loader2, Repeat } from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Alert } from "@/components/ui/alert";
import { getFollowUpCalendar } from "@/lib/services/treatments";
import type { IFollowUpEvent } from "@/lib/types";

const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
/** Patient chips shown in a day cell before "+N more". */
const CELL_LIMIT = 3;

const STATUS_META: Record<IFollowUpEvent["status"], { label: string; chip: string; variant: "warning" | "primary" | "default" }> = {
  due: { label: "Due soon", chip: "bg-warning-bg text-warning-text", variant: "warning" },
  scheduled: { label: "Scheduled", chip: "bg-primary-100/70 text-primary-900", variant: "primary" },
  past: { label: "Past", chip: "bg-bg-subtle text-text-tertiary", variant: "default" },
};

function iso(d: Date): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

/** The 6-week grid (Sunday first) that contains the given month. */
function monthGrid(year: number, month: number): Date[] {
  const first = new Date(year, month, 1);
  const start = new Date(year, month, 1 - first.getDay());
  return Array.from({ length: 42 }, (_, i) => new Date(start.getFullYear(), start.getMonth(), start.getDate() + i));
}

export function FollowUpCalendar({
  version,
  onReschedule,
}: {
  /** Bump to refetch (e.g. after a reschedule). */
  version: number;
  onReschedule: (event: IFollowUpEvent) => void;
}) {
  const todayIso = iso(new Date());
  const [cursor, setCursor] = useState(() => {
    const now = new Date();
    return { year: now.getFullYear(), month: now.getMonth() };
  });
  const [selected, setSelected] = useState<string>(todayIso);
  // Results are stored with the request they answer, so "loading" is simply
  // "the stored result is not for the month on screen".
  const [result, setResult] = useState<{ key: string; events: IFollowUpEvent[]; error: string } | null>(null);

  const days = useMemo(() => monthGrid(cursor.year, cursor.month), [cursor]);
  const from = iso(days[0]);
  const to = iso(days[days.length - 1]);
  const requestKey = `${from}|${to}|${version}`;

  useEffect(() => {
    let cancelled = false;
    getFollowUpCalendar(from, to)
      .then((res) => !cancelled && setResult({ key: requestKey, events: res.data?.events ?? [], error: "" }))
      .catch(
        (err: unknown) =>
          !cancelled &&
          setResult({ key: requestKey, events: [], error: err instanceof Error ? err.message : "Failed to load the calendar" })
      );
    return () => {
      cancelled = true;
    };
  }, [from, to, requestKey]);

  const loading = result?.key !== requestKey;
  const events = useMemo(() => (loading ? [] : result?.events ?? []), [loading, result]);

  const byDate = useMemo(() => {
    const map = new Map<string, IFollowUpEvent[]>();
    for (const e of events) map.set(e.date, [...(map.get(e.date) ?? []), e]);
    return map;
  }, [events]);

  const monthLabel = new Date(cursor.year, cursor.month, 1).toLocaleDateString("en-US", { month: "long", year: "numeric" });
  const monthEvents = events.filter((e) => new Date(e.date + "T00:00:00").getMonth() === cursor.month);
  const dueCount = monthEvents.filter((e) => e.status === "due").length;
  const selectedEvents = byDate.get(selected) ?? [];

  const shiftMonth = (delta: number) =>
    setCursor(({ year, month }) => {
      const d = new Date(year, month + delta, 1);
      return { year: d.getFullYear(), month: d.getMonth() };
    });

  const goToday = () => {
    const now = new Date();
    setCursor({ year: now.getFullYear(), month: now.getMonth() });
    setSelected(todayIso);
  };

  return (
    <div className="grid gap-4 lg:grid-cols-[1fr_300px]">
      {/* ── Month grid ── */}
      <div className="matte-surface rounded-[16px] border p-3 sm:p-4">
        <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
          <div className="flex items-center gap-2">
            <Button variant="outline" size="sm" onClick={() => shiftMonth(-1)} aria-label="Previous month">
              <ChevronLeft className="h-4 w-4" />
            </Button>
            <p className="min-w-[140px] text-center text-sm font-semibold text-text-primary">{monthLabel}</p>
            <Button variant="outline" size="sm" onClick={() => shiftMonth(1)} aria-label="Next month">
              <ChevronRight className="h-4 w-4" />
            </Button>
            <Button variant="ghost" size="sm" onClick={goToday}>
              Today
            </Button>
            {loading && <Loader2 className="h-4 w-4 animate-spin text-primary-600" />}
          </div>
          <p className="text-xs text-text-tertiary">
            {monthEvents.length} visit{monthEvents.length === 1 ? "" : "s"} this month
            {dueCount > 0 && <span className="text-warning-text"> · {dueCount} due soon</span>}
          </p>
        </div>

        {result?.error && !loading && <Alert variant="danger" className="mb-3">{result.error}</Alert>}

        <div className="grid grid-cols-7 gap-px overflow-hidden rounded-[10px] border border-border-light bg-border-light">
          {WEEKDAYS.map((d) => (
            <div key={d} className="bg-bg-subtle py-1.5 text-center text-[11px] font-medium text-text-tertiary">
              {d}
            </div>
          ))}
          {days.map((d) => {
            const key = iso(d);
            const inMonth = d.getMonth() === cursor.month;
            const dayEvents = byDate.get(key) ?? [];
            const isSelected = key === selected;
            return (
              <button
                key={key}
                type="button"
                onClick={() => setSelected(key)}
                aria-pressed={isSelected}
                aria-label={`${d.toDateString()}: ${dayEvents.length} follow-up${dayEvents.length === 1 ? "" : "s"}`}
                className={`flex min-h-[76px] flex-col items-stretch gap-0.5 p-1 text-left transition-colors sm:min-h-[92px] sm:p-1.5 ${
                  isSelected ? "bg-primary-50 ring-2 ring-inset ring-primary-400" : "bg-bg-card hover:bg-bg-subtle"
                } ${inMonth ? "" : "opacity-45"}`}
              >
                <span
                  className={`mb-0.5 inline-flex h-5 w-5 items-center justify-center self-start rounded-full text-[11px] font-medium ${
                    key === todayIso ? "bg-primary-600 text-white" : "text-text-secondary"
                  }`}
                >
                  {d.getDate()}
                </span>
                {dayEvents.slice(0, CELL_LIMIT).map((e) => (
                  <span
                    key={e.plan_id}
                    className={`truncate rounded-[4px] px-1 py-px text-[10.5px] font-medium ${STATUS_META[e.status].chip}`}
                  >
                    {e.patient_name}
                  </span>
                ))}
                {dayEvents.length > CELL_LIMIT && (
                  <span className="px-1 text-[10px] text-text-tertiary">+{dayEvents.length - CELL_LIMIT} more</span>
                )}
              </button>
            );
          })}
        </div>

        <div className="mt-3 flex flex-wrap gap-3 text-[11px] text-text-tertiary">
          {(Object.keys(STATUS_META) as IFollowUpEvent["status"][]).map((s) => (
            <span key={s} className="inline-flex items-center gap-1.5">
              <span className={`h-2.5 w-2.5 rounded-[3px] ${STATUS_META[s].chip}`} />
              {STATUS_META[s].label}
            </span>
          ))}
        </div>
      </div>

      {/* ── Selected day ── */}
      <div className="matte-surface rounded-[16px] border p-4">
        <p className="text-sm font-semibold text-text-primary">
          {new Date(selected + "T00:00:00").toLocaleDateString("en-US", { weekday: "long", month: "long", day: "numeric" })}
        </p>
        <p className="mb-3 text-xs text-text-tertiary">
          {selectedEvents.length === 0
            ? "No follow-ups"
            : `${selectedEvents.length} follow-up${selectedEvents.length === 1 ? "" : "s"}`}
        </p>
        <ul className="space-y-2">
          {selectedEvents.map((e) => (
            <li key={e.plan_id} className="rounded-[10px] border border-border-light p-3">
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <Link
                    href={`/monitoring?patient=${e.patient_id}`}
                    className="block truncate text-sm font-medium text-text-primary hover:text-primary-700 hover:underline"
                  >
                    {e.patient_name}
                  </Link>
                  <p className="truncate text-xs capitalize text-text-tertiary">
                    {e.plan_name}
                    {e.phase ? ` · ${e.phase}` : ""}
                  </p>
                </div>
                <Badge variant={STATUS_META[e.status].variant} size="sm">
                  {STATUS_META[e.status].label}
                </Badge>
              </div>
              {e.rescheduled && (
                <p className="mt-1.5 inline-flex items-center gap-1 text-[11px] text-text-tertiary">
                  <Repeat className="h-3 w-3" />
                  Moved from{" "}
                  {new Date(e.original_date + "T00:00:00").toLocaleDateString("en-US", { month: "short", day: "numeric" })}
                </p>
              )}
              {e.status !== "past" && (
                <div className="mt-2 flex justify-end">
                  <Button variant="outline" size="sm" onClick={() => onReschedule(e)}>
                    Reschedule
                  </Button>
                </div>
              )}
            </li>
          ))}
        </ul>
      </div>
    </div>
  );
}
