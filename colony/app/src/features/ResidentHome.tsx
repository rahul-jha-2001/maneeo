import { router } from "expo-router";
import type { TFunction } from "i18next";
import { useEffect, useMemo, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { AccessibilityInfo, Pressable, StyleSheet, Text, View } from "react-native";

import { getClockOffset } from "../api/client";
import type { MeFlat, RequestSummary, VisitOut } from "../api/types";
import { countdownParts, formatCountdown, secondsLeft } from "../gate/countdown";
import { needsCheck, pendingApproverFlats } from "../home/visits";
import { api } from "../session";
import {
  Button,
  Card,
  ErrorText,
  Group,
  Icon,
  Label,
  Loadable,
  Muted,
  Photo,
  Section,
  Strong,
  type IconName,
} from "../ui";
import { radius, type, usePalette } from "../ui/theme";
import { useNow } from "../ui/useNow";
import { useGet, useSend } from "./api";
import { DuesCard } from "./Dues";
import { RequestCard } from "./RequestCard";
import { VisitCard } from "./VisitCard";

type Page<T> = { items: T[] };

function visitHeadline(visit: VisitOut, t: TFunction): string {
  if ((visit.kind === "delivery" || visit.kind === "cab") && visit.company) {
    return t("visit.fromCompany", { kind: t(`kind.${visit.kind}`), company: visit.company });
  }
  return visit.visitor_name ?? visit.company ?? t(`kind.${visit.kind}`);
}

const useVisits = (societyId: string, flats: MeFlat[]) =>
  useGet<Page<VisitOut>>(`/api/societies/${societyId}/visits`, { limit: 30 }, (query) => {
    const serverNow = Date.now() + getClockOffset();
    const hasWaiting = (query.state.data?.items ?? []).some(
      (v) => pendingApproverFlats(v, flats, serverNow).length > 0,
    );
    return hasWaiting ? 4000 : 5000;
  });

function VisitorAlertCard({
  visit,
  flat,
  showFlatLabel,
  offsetMs,
  now,
  onDecide,
}: {
  visit: VisitOut;
  flat: MeFlat;
  showFlatLabel: boolean;
  offsetMs: number;
  now: number;
  onDecide: (decision: "approved" | "refused") => Promise<void>;
}) {
  const { t } = useTranslation();
  const p = usePalette();
  const headline = visitHeadline(visit, t);
  const left = secondsLeft(visit.expires_at, offsetMs, now);
  const underMinute = left > 0 && left < 60;
  const parts = countdownParts(left);
  const spokenTime =
    parts.minutes > 0
      ? t("visit.timeLeftMinSecWords", parts)
      : t("visit.timeLeftSecWords", { seconds: parts.seconds });

  const subParts = [
    visit.visitor_name && visit.visitor_name !== headline ? visit.visitor_name : null,
    visit.gate_name,
    visit.vehicle_number,
    visit.party_size > 1 ? t("visit.people", { count: visit.party_size }) : null,
  ].filter(Boolean);

  return (
    <Card tone="warn">
      {showFlatLabel ? <Strong>{flat.label}</Strong> : null}
      {visit.photo ? <Photo uri={visit.photo.url} label={t("photo.visitor")} size="full" /> : null}
      <Strong style={styles.alertTitle}>{headline}</Strong>
      {subParts.length ? <Muted>{subParts.join(" · ")}</Muted> : null}
      <Text
        accessibilityLabel={spokenTime}
        style={[styles.countdown, { color: underMinute ? p.onWarn : p.text }]}
      >
        {t("visit.timeLeft", { time: formatCountdown(left) })}
      </Text>
      <View style={styles.alertButtons}>
        <Button
          big
          grow
          kind="secondary"
          icon="close"
          label={t("visit.refuse")}
          onPress={() => onDecide("refused")}
        />
        <Button
          big
          grow
          kind="primary"
          icon="check"
          label={t("visit.approve")}
          onPress={() => onDecide("approved")}
        />
      </View>
    </Card>
  );
}

/** Someone is standing at the gate: this goes above everything else on the page. */
export function WaitingVisitors({
  societyId,
  flats,
}: {
  societyId: string;
  flats: MeFlat[];
}) {
  const { t } = useTranslation();
  const visits = useVisits(societyId, flats);
  const [showAll, setShowAll] = useState(false);
  const [outcome, setOutcome] = useState<string | null>(null);
  const [actionError, setActionError] = useState<unknown>(null);

  const decide = useSend(
    ({ visitId, flatId, decision }: { visitId: string; flatId: string; decision: "approved" | "refused" }) =>
      api(`/api/societies/${societyId}/visits/${visitId}/decision`, {
        method: "POST",
        body: { flat_id: flatId, decision },
      }),
  );

  const offsetMs = getClockOffset();
  const maybeWaiting = (visits.data?.items ?? []).some(
    (v) =>
      (v.status === "waiting" || v.status === "approved" || v.status === "inside") &&
      v.flats.some((f) => f.decision === "pending"),
  );
  const now = useNow(maybeWaiting ? 1000 : 30_000);
  const serverNow = now + offsetMs;

  const waiting = useMemo(() => {
    const rows: { visit: VisitOut; flat: MeFlat }[] = [];
    for (const visit of visits.data?.items ?? []) {
      for (const flat of pendingApproverFlats(visit, flats, serverNow)) {
        rows.push({ visit, flat });
      }
    }
    rows.sort((a, b) => Date.parse(a.visit.expires_at) - Date.parse(b.visit.expires_at));
    return rows;
  }, [visits.data?.items, flats, serverNow]);

  const announcedArrival = useRef(new Set<string>());
  const announcedMinute = useRef(new Set<string>());

  useEffect(() => {
    for (const { visit } of waiting) {
      const key = `${visit.id}:${visit.asked_at}`;
      const who = visitHeadline(visit, t);
      if (!announcedArrival.current.has(key)) {
        announcedArrival.current.add(key);
        // The last answer must not sit above a new visitor as if it were theirs.
        setOutcome(null);
        AccessibilityInfo.announceForAccessibility(t("visit.arrivedAnnouncement", { who }));
      }
      const left = secondsLeft(visit.expires_at, offsetMs, now);
      if (left > 0 && left <= 60 && !announcedMinute.current.has(key)) {
        announcedMinute.current.add(key);
        AccessibilityInfo.announceForAccessibility(t("visit.oneMinuteAnnouncement", { who }));
      }
    }
  }, [waiting, offsetMs, now, t]);

  useEffect(() => {
    if (!outcome) return;
    const timer = setTimeout(() => setOutcome(null), 8000);
    return () => clearTimeout(timer);
  }, [outcome]);

  async function handleDecide(visit: VisitOut, flat: MeFlat, decision: "approved" | "refused") {
    setActionError(null);
    setOutcome(null);
    try {
      await decide.mutateAsync({ visitId: visit.id, flatId: flat.id, decision });
      const who = visitHeadline(visit, t);
      setOutcome(
        t(decision === "approved" ? "visit.approvedOutcome" : "visit.refusedOutcome", { who }),
      );
    } catch (e) {
      setActionError(e);
    }
  }

  const visible = showAll ? waiting : waiting.slice(0, 1);
  const showFlatLabel = flats.length > 1;

  return (
    <>
      {visits.error ? <Loadable query={visits}>{null}</Loadable> : null}
      {outcome ? (
        <Card tone="soft">
          <Strong accessibilityLiveRegion="polite">{outcome}</Strong>
        </Card>
      ) : null}
      <ErrorText error={actionError} />
      {visible.map(({ visit, flat }) => (
        <VisitorAlertCard
          key={`${visit.id}:${flat.id}`}
          visit={visit}
          flat={flat}
          showFlatLabel={showFlatLabel}
          offsetMs={offsetMs}
          now={now}
          onDecide={(decision) => handleDecide(visit, flat, decision)}
        />
      ))}
      {waiting.length > 1 ? (
        <Button
          kind="secondary"
          label={
            showAll
              ? t("home.showLessWaiting")
              : t("home.moreWaiting", { count: waiting.length - 1 })
          }
          onPress={() => setShowAll((s) => !s)}
        />
      ) : null}
    </>
  );
}

type Action = { label: string; icon: IconName; path: "/requests/new" | "/passes" | "/family" };

/** The frequent jobs, in reach without scrolling. */
export function HomeActions({ societyId, flat }: { societyId: string; flat: MeFlat }) {
  const { t } = useTranslation();
  const p = usePalette();
  const actions: Action[] = [
    { label: t("home.raise"), icon: "wrench-outline", path: "/requests/new" },
    ...(flat.approves_visitors
      ? [{ label: t("home.passes"), icon: "ticket-confirmation-outline", path: "/passes" } as const]
      : []),
    { label: t("home.family"), icon: "home-account", path: "/family" },
  ];
  return (
    <View style={styles.actions}>
      {actions.map(({ label, icon, path }, i) => {
        const main = i === 0;
        return (
          <Pressable
            key={path}
            accessibilityRole="button"
            onPress={() => router.push({ pathname: path, params: { societyId, flatId: flat.id } })}
            style={({ pressed }) => [
              styles.action,
              { backgroundColor: main ? p.accent : p.card, borderColor: main ? p.accent : p.line },
              pressed && { opacity: 0.8 },
            ]}
          >
            <Icon name={icon} size={26} color={main ? p.onAccent : p.accent} />
            <Label style={[styles.actionText, main && { color: p.onAccent }]}>{label}</Label>
          </Pressable>
        );
      })}
    </View>
  );
}

export function ResidentHome({ societyId, flat }: { societyId: string; flat: MeFlat }) {
  const { t } = useTranslation();
  const visits = useVisits(societyId, [flat]);
  const requests = useGet<Page<RequestSummary>>(`/api/societies/${societyId}/requests`, {
    view: "mine",
    status: ["queued", "assigned", "visited", "waiting", "done"],
    limit: 5,
  });
  const toCheck = (visits.data?.items ?? []).filter((v) => needsCheck(v, flat));

  return (
    <>
      {flat.sees_bills ? <DuesCard societyId={societyId} flatId={flat.id} /> : null}
      {/* One at a time, so old questions do not push the rest of the page away. */}
      {toCheck[0] ? (
        <VisitCard key={toCheck[0].id} societyId={societyId} visit={toCheck[0]} flat={flat} />
      ) : null}
      {toCheck.length > 1 ? (
        <Button
          kind="secondary"
          label={t("home.moreToCheck", { count: toCheck.length - 1 })}
          onPress={() => router.push({ pathname: "/visits", params: { societyId } })}
        />
      ) : null}
      <Section
        title={t("home.requests")}
        link={{
          label: t("home.seeAll"),
          onPress: () => router.push({ pathname: "/requests", params: { societyId } }),
        }}
      />
      <Loadable query={requests} empty={!requests.data?.items.length}>
        <Group>
          {requests.data?.items.map((r) => (
            <RequestCard key={r.id} societyId={societyId} request={r} />
          ))}
        </Group>
      </Loadable>
    </>
  );
}

const styles = StyleSheet.create({
  alertTitle: { fontSize: 19, lineHeight: 27 },
  countdown: { fontFamily: type.bold, fontSize: 18, lineHeight: 25 },
  alertButtons: { flexDirection: "row", gap: 8, alignItems: "stretch" },
  actions: { flexDirection: "row", gap: 8 },
  action: {
    flex: 1,
    minHeight: 88,
    padding: 8,
    gap: 4,
    borderWidth: 1,
    borderRadius: radius.medium,
    alignItems: "center",
    justifyContent: "center",
  },
  actionText: { textAlign: "center", fontSize: 14, lineHeight: 20 },
});
