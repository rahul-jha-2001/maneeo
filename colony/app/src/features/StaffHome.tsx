import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import type { GateToday, RequestCounts, RequestSummary } from "../api/types";
import { can } from "../home/access";
import { useProfiles } from "../session";
import { Body, Button, Card, Choices, Loadable, Row, Strong, Title } from "../ui";
import { useGet, usePages } from "./api";
import { RequestCard } from "./RequestCard";

export function RequestList({
  societyId,
  query,
}: {
  societyId: string;
  query: Record<string, string | boolean | string[]>;
}) {
  const { t } = useTranslation();
  const list = usePages<RequestSummary>(`/api/societies/${societyId}/requests`, query);
  return (
    <Loadable query={list} empty={!list.items.length}>
      {list.items.map((r) => (
        <RequestCard key={r.id} societyId={societyId} request={r} />
      ))}
      {list.hasNextPage ? (
        <Button kind="secondary" label={t("common.more")} onPress={() => list.fetchNextPage()} />
      ) : null}
    </Loadable>
  );
}

const OPEN = ["queued", "assigned", "visited", "waiting"];

export function WorkerHome({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  const query = { view: "jobs", status: ["assigned", "visited", "waiting"] };
  const jobs = usePages<RequestSummary>(`/api/societies/${societyId}/requests`, query);
  return (
    <>
      <Title>{t("home.jobs", { count: jobs.items.length })}</Title>
      <RequestList societyId={societyId} query={query} />
      <Button kind="secondary" label={t("home.raise")} onPress={() => router.push({ pathname: "/requests/new", params: { societyId } })} />
    </>
  );
}

export function SecretaryHome({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  return (
    <>
      <Title>{t("home.blockRequests")}</Title>
      <RequestList societyId={societyId} query={{ view: "block", status: [...OPEN, "done"] }} />
      <Button kind="secondary" label={t("home.raise")} onPress={() => router.push({ pathname: "/requests/new", params: { societyId } })} />
    </>
  );
}

export function OfficeHome({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  const base = `/api/societies/${societyId}`;
  const { me } = useProfiles();
  const today = useGet<GateToday>(`${base}/register/today`, undefined, 30000);
  const counts = useGet<RequestCounts>(`${base}/requests/counts`, undefined, 30000);
  const [filter, setFilter] = useState<"queued" | "open" | "overdue">("queued");
  const query: Record<string, string | boolean | string[]> =
    filter === "queued"
      ? { view: "office", status: ["queued"] }
      : filter === "open"
        ? { view: "office", status: OPEN }
        : { view: "office", overdue: true };
  const numbers: [string, number | undefined][] = [
    [t("home.entriesToday"), today.data?.entries_today],
    [t("home.insideNow"), today.data?.inside_now],
    [t("home.waitingNow"), today.data?.waiting_now],
    [t("home.flaggedToday"), today.data?.flagged_today],
    [t("home.queued"), counts.data?.queued],
    [t("home.inProgress"), counts.data?.in_progress],
    [t("home.overdue"), counts.data?.overdue],
  ];
  return (
    <>
      <Title>{t("home.today")}</Title>
      <Loadable query={today}>
        <Card>
          {numbers.map(([label, value]) => (
            <Row key={label}>
              <Body style={{ flex: 1 }}>{label}</Body>
              <Strong>{value ?? "–"}</Strong>
            </Row>
          ))}
        </Card>
      </Loadable>
      <Button label={t("home.register")} onPress={() => router.push({ pathname: "/register", params: { societyId } })} />
      {can(me, societyId, "staff") ? (
        <Button label={t("attendance.title")} onPress={() => router.push({ pathname: "/attendance", params: { societyId } })} />
      ) : null}
      <Choices
        options={[
          { value: "queued", label: t("home.toAssign") },
          { value: "open", label: t("home.allOpen") },
          { value: "overdue", label: t("home.overdue") },
        ]}
        value={filter}
        onChange={setFilter}
      />
      <RequestList societyId={societyId} query={query} />
      <Button kind="secondary" label={t("home.raise")} onPress={() => router.push({ pathname: "/requests/new", params: { societyId } })} />
    </>
  );
}
