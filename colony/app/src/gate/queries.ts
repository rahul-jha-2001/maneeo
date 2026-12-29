import { useQuery } from "@tanstack/react-query";
import { useEffect, useRef, useSyncExternalStore } from "react";
import { useTranslation } from "react-i18next";
import { AccessibilityInfo, Vibration } from "react-native";

import { ApiError, NetworkError, type Request } from "../api/client";
import type { BlockOut, GateDesk, VisitOut } from "../api/types";
import { api } from "../session";
import { answeredVisits, effectiveStatus, type EffectiveStatus } from "./visitState";

let isOnline = true;
const listeners = new Set<() => void>();

function setOnline(next: boolean) {
  if (isOnline === next) return;
  isOnline = next;
  listeners.forEach((fn) => fn());
}

export function resetGateOnline() {
  setOnline(true);
}

export function useGateOnline(): boolean {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => isOnline,
  );
}

/** Runs a gate API request and updates online status from the result. */
export async function gateCall<T>(path: string, request?: Request): Promise<T> {
  try {
    const result = await api<T>(path, request);
    setOnline(true);
    return result;
  } catch (error) {
    if (error instanceof NetworkError || (error instanceof ApiError && error.status >= 500)) {
      setOnline(false);
    } else {
      // A 4xx response means the server is reachable.
      setOnline(true);
    }
    throw error;
  }
}

export function useGateDesk(societyId: string) {
  const online = useGateOnline();
  return useQuery({
    queryKey: ["gate-desk", societyId],
    queryFn: () => gateCall<GateDesk>(`/api/societies/${societyId}/gate/desk`),
    enabled: Boolean(societyId),
    refetchInterval: online ? false : 4000,
    refetchOnWindowFocus: "always",
  });
}

export function useGateVisits(societyId: string, enabled: boolean) {
  return useQuery({
    queryKey: ["gate-visits", societyId],
    queryFn: () => gateCall<VisitOut[]>(`/api/societies/${societyId}/gate/visits`),
    enabled: Boolean(societyId) && enabled,
    refetchInterval: 4000,
    refetchOnWindowFocus: "always",
    staleTime: 0,
  });
}

export function useGateBlocks(societyId: string) {
  return useQuery({
    queryKey: ["gate-blocks", societyId],
    queryFn: () => gateCall<BlockOut[]>(`/api/societies/${societyId}/blocks`),
    enabled: Boolean(societyId),
    staleTime: 60_000,
  });
}

export function useShiftVisits(societyId: string, shiftId: string | undefined) {
  return useQuery({
    queryKey: ["gate-shift-visits", societyId, shiftId],
    queryFn: () => gateCall<VisitOut[]>(`/api/societies/${societyId}/gate/shifts/${shiftId}/visits`),
    enabled: Boolean(societyId && shiftId),
    refetchOnWindowFocus: "always",
  });
}

/** Vibrates briefly and announces for screen readers when a waiting visitor is answered in the app. */
export function useGateAnswerFeedback(visits: VisitOut[] | undefined, serverNow: number) {
  const { t } = useTranslation();
  const previous = useRef<Map<string, EffectiveStatus> | null>(null);

  useEffect(() => {
    if (!visits) return;
    if (previous.current !== null) {
      const updated = answeredVisits(previous.current, visits);
      if (updated.length > 0) {
        Vibration.vibrate(400);
        for (const visit of updated) {
          const flat = visit.flats.map((f) => f.label).join(", ");
          const who = visit.visitor_name ?? visit.company ?? t(`kind.${visit.kind}`);
          const key =
            visit.status === "approved" ? "gate.answeredApprovedAlert" : "gate.answeredRefusedAlert";
          AccessibilityInfo.announceForAccessibility(t(key, { flat, who }));
        }
      }
    }
    previous.current = new Map(visits.map((v) => [v.id, effectiveStatus(v, serverNow)]));
  }, [visits, serverNow, t]);
}
