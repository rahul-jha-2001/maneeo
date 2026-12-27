import { router } from "expo-router";
import { useTranslation } from "react-i18next";

import type { MeFlat, RequestSummary, VisitOut } from "../api/types";
import { needsAnswer, needsCheck } from "../home/visits";
import { Button, Loadable, Muted, Title } from "../ui";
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

export function ResidentHome({ societyId, flat }: { societyId: string; flat: MeFlat }) {
  const { t } = useTranslation();
  const visits = useVisits(societyId);
  const requests = useGet<Page<RequestSummary>>(`/api/societies/${societyId}/requests`, {
    view: "mine",
    status: ["queued", "assigned", "visited", "waiting", "done"],
    limit: 5,
  });
  const toCheck = (visits.data?.items ?? []).filter((v) => needsCheck(v, flat));
  const go = (pathname: "/passes" | "/daily-help" | "/family" | "/requests/new") => () =>
    router.push({ pathname, params: { societyId, flatId: flat.id } });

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
      <Button big label={t("home.raise")} onPress={go("/requests/new")} />
      {flat.approves_visitors ? <Button kind="secondary" label={t("home.passes")} onPress={go("/passes")} /> : null}
      <Button kind="secondary" label={t("home.dailyHelp")} onPress={go("/daily-help")} />
      <Button kind="secondary" label={t("home.family")} onPress={go("/family")} />
      <Muted>{flat.label}</Muted>
    </>
  );
}
