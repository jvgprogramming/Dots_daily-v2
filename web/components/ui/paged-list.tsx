"use client";

import { useState } from "react";
import { cn } from "@/lib/utils";
import { Pagination } from "./pagination";

/**
 * Client-side pagination over an already-loaded list.
 *
 * `resetKey` should change whenever the underlying list is re-filtered
 * (e.g. a filter value) so the view jumps back to page 1. The current page is
 * also clamped, so a list that shrinks on refresh never shows an empty page.
 */
export function usePagedList<T>(items: T[], perPage: number, resetKey?: unknown) {
  const [page, setPage] = useState(1);
  const [seenKey, setSeenKey] = useState(resetKey);
  if (seenKey !== resetKey) {
    setSeenKey(resetKey);
    setPage(1);
  }

  const total = items.length;
  const totalPages = Math.max(1, Math.ceil(total / perPage));
  const currentPage = Math.min(page, totalPages);
  const start = (currentPage - 1) * perPage;

  return {
    pageItems: items.slice(start, start + perPage),
    currentPage,
    totalPages,
    total,
    from: total === 0 ? 0 : start + 1,
    to: Math.min(start + perPage, total),
    setPage,
  };
}

/** "Showing x–y of z" + page buttons. Renders nothing when one page fits all. */
export function PagedListFooter({
  pager,
  className,
}: {
  pager: Pick<
    ReturnType<typeof usePagedList>,
    "currentPage" | "totalPages" | "total" | "from" | "to" | "setPage"
  >;
  className?: string;
}) {
  if (pager.totalPages <= 1) return null;
  return (
    <div
      className={cn(
        "mt-4 flex flex-col items-center justify-between gap-3 border-t border-border-light pt-4 sm:flex-row",
        className
      )}
    >
      <p className="text-xs text-text-tertiary">
        Showing {pager.from}–{pager.to} of {pager.total}
      </p>
      <Pagination
        currentPage={pager.currentPage}
        totalPages={pager.totalPages}
        onPageChange={pager.setPage}
      />
    </div>
  );
}
