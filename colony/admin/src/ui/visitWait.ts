import type { TFunction } from "i18next";
import { useEffect, useState } from "react";

import type { Schemas } from "../api/types";

type VisitStatus = Schemas["VisitOut"]["status"];
type FlatDecision = Schemas["VisitFlat"]["decision"];

export function effectiveVisitStatus(status: VisitStatus, expiresAt: string, now: number): VisitStatus {
  const end = Date.parse(expiresAt);
  if (status === "waiting" && Number.isFinite(end) && now >= end) return "expired";
  return status;
}

export function effectiveFlatDecision(decision: FlatDecision, status: VisitStatus): FlatDecision {
  if (decision === "pending" && status === "expired") return "no_response";
  return decision;
}

export function timeLeftWords(t: TFunction, expiresAt: string, now: number): string {
  const leftMs = Date.parse(expiresAt) - now;
  if (!Number.isFinite(leftMs) || leftMs < 60_000) return t("gate.lessThanMinute");
  return t("gate.timeLeft", { count: Math.ceil(leftMs / 60_000) });
}

/** Keeps waiting visits ticking down in words and flipping to expired at `expires_at`. */
export function useExpiryClock(expiresAts: string[]): number {
  const [now, setNow] = useState(() => Date.now());
  const key = expiresAts.join(",");

  useEffect(() => {
    if (!key) return;
    const current = Date.now();
    const pending = key
      .split(",")
      .map((value) => Date.parse(value) - current)
      .filter((left) => Number.isFinite(left) && left > 0);
    if (pending.length === 0) return;

    const tick = () => setNow(Date.now());
    const interval = setInterval(tick, 1000);
    const timers = pending
      .filter((left) => left <= 86_400_000)
      .map((left) => setTimeout(tick, left));
    const onVisible = () => {
      if (document.visibilityState === "visible") tick();
    };
    document.addEventListener("visibilitychange", onVisible);

    return () => {
      clearInterval(interval);
      timers.forEach(clearTimeout);
      document.removeEventListener("visibilitychange", onVisible);
    };
  }, [key]);

  return now;
}
