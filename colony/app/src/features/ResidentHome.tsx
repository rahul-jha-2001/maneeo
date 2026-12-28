import { router } from "expo-router";
import { useTranslation } from "react-i18next";
import { Pressable, StyleSheet, View } from "react-native";

import type { MeFlat, RequestSummary, VisitOut } from "../api/types";
import { needsAnswer, needsCheck } from "../home/visits";
import { Button, Group, Icon, Label, Loadable, Section, type IconName } from "../ui";
import { radius, usePalette } from "../ui/theme";
import { useNow } from "../ui/useNow";
import { useGet } from "./api";
import { DuesCard } from "./Dues";
import { RequestCard } from "./RequestCard";
import { VisitCard } from "./VisitCard";

type Page<T> = { items: T[] };

const useVisits = (societyId: string) =>
  useGet<Page<VisitOut>>(`/api/societies/${societyId}/visits`, { limit: 30 }, 5000);

/** Someone is standing at the gate: this goes above everything else on the page. */
export function WaitingVisitors({ societyId, flat }: { societyId: string; flat: MeFlat }) {
  const visits = useVisits(societyId);
  const now = useNow(30_000);
  return (
    <>
      {visits.error ? <Loadable query={visits}>{null}</Loadable> : null}
      {(visits.data?.items ?? [])
        .filter((v) => needsAnswer(v, flat, now))
        .map((visit) => (
          <VisitCard key={visit.id} societyId={societyId} visit={visit} flat={flat} />
        ))}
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
  const visits = useVisits(societyId);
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
      {toCheck[0] ? <VisitCard key={toCheck[0].id} societyId={societyId} visit={toCheck[0]} flat={flat} /> : null}
      {toCheck.length > 1 ? (
        <Button
          kind="secondary"
          label={t("home.moreToCheck", { count: toCheck.length - 1 })}
          onPress={() => router.push({ pathname: "/visits", params: { societyId } })}
        />
      ) : null}
      <Section
        title={t("home.requests")}
        link={{ label: t("home.seeAll"), onPress: () => router.push({ pathname: "/requests", params: { societyId } }) }}
      />
      <Loadable query={requests} empty={!requests.data?.items.length}>
        <Group>
          {requests.data?.items.map((r) => <RequestCard key={r.id} societyId={societyId} request={r} />)}
        </Group>
      </Loadable>
    </>
  );
}

const styles = StyleSheet.create({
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
