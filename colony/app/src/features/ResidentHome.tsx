import { router } from "expo-router";
import { useTranslation } from "react-i18next";
import { StyleSheet, View } from "react-native";

import type { MeFlat, RequestSummary, VisitOut } from "../api/types";
import { needsAnswer, needsCheck } from "../home/visits";
import { Button, Loadable, Row, Title } from "../ui";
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

/** The frequent jobs, in reach without scrolling. */
export function HomeActions({ societyId, flat }: { societyId: string; flat: MeFlat }) {
  const { t } = useTranslation();
  const go = (pathname: "/passes" | "/daily-help" | "/family" | "/requests/new") => () =>
    router.push({ pathname, params: { societyId, flatId: flat.id } });
  const actions = [
    { label: t("home.raise"), path: "/requests/new" as const },
    ...(flat.approves_visitors ? [{ label: t("home.passes"), path: "/passes" as const }] : []),
    { label: t("home.dailyHelp"), path: "/daily-help" as const },
    { label: t("home.family"), path: "/family" as const },
  ];
  return (
    <Row>
      {actions.map((a) => (
        <View key={a.path} style={styles.action}>
          <Button big kind={a.path === "/requests/new" ? "primary" : "secondary"} label={a.label} onPress={go(a.path)} />
        </View>
      ))}
    </Row>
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
      {toCheck.map((visit) => (
        <VisitCard key={visit.id} societyId={societyId} visit={visit} flat={flat} />
      ))}
      {flat.sees_bills ? <DuesCard societyId={societyId} flatId={flat.id} /> : null}
      <Title>{t("home.requests")}</Title>
      <Loadable query={requests} empty={!requests.data?.items.length}>
        {requests.data?.items.map((r) => <RequestCard key={r.id} societyId={societyId} request={r} />)}
      </Loadable>
    </>
  );
}

const styles = StyleSheet.create({ action: { flexBasis: "45%", flexGrow: 1 } });
