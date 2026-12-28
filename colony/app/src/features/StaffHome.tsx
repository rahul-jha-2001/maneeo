import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Pressable, StyleSheet } from "react-native";

import type { GateToday, RequestCounts, RequestSummary } from "../api/types";
import { can } from "../home/access";
import { useProfiles } from "../session";
import { Body, Button, Card, Choices, Loadable, Strong, Title } from "../ui";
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
  const query = { view: "jobs", status: ["assigned", "visited", "waiting"], sort: "due" };
  const jobs = usePages<RequestSummary>(`/api/societies/${societyId}/requests`, query);
  return (
    <>
      <Title>{t("home.jobs", { count: jobs.items.length })}</Title>
      <Button label={t("home.raise")} onPress={() => router.push({ pathname: "/requests/new", params: { societyId } })} />
      <RequestList societyId={societyId} query={query} />
    </>
  );
}

export function SecretaryHome({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  return (
    <>
      <Title>{t("home.blockRequests")}</Title>
      <Button label={t("home.raise")} onPress={() => router.push({ pathname: "/requests/new", params: { societyId } })} />
      <RequestList societyId={societyId} query={{ view: "block", status: [...OPEN, "done"], sort: "due" }} />
    </>
  );
}

type Line = [label: string, value: number | undefined, open: () => void];

function Numbers({ lines }: { lines: Line[] }) {
  return (
    <Card>
      {lines.map(([label, value, open]) => (
        <Pressable key={label} accessibilityRole="button" onPress={open} style={styles.line}>
          <Body style={{ flex: 1 }}>{label}</Body>
          <Strong>{value ?? "–"}</Strong>
        </Pressable>
      ))}
    </Card>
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
      ? { view: "office", status: ["queued"], sort: "due" }
      : filter === "open"
        ? { view: "office", status: OPEN, sort: "due" }
        : { view: "office", overdue: true, sort: "due" };
  const register = (flagged?: "1") => () =>
    router.push({ pathname: "/register", params: { societyId, ...(flagged ? { flagged } : {}) } });
  const gate: Line[] = [
    [t("home.entriesToday"), today.data?.entries_today, register()],
    [t("home.insideNow"), today.data?.inside_now, register()],
    [t("home.waitingNow"), today.data?.waiting_now, register()],
    [t("home.flaggedToday"), today.data?.flagged_today, register("1")],
  ];
  const requests: Line[] = [
    [t("home.queued"), counts.data?.queued, () => setFilter("queued")],
    [t("home.inProgress"), counts.data?.in_progress, () => setFilter("open")],
    [t("home.overdue"), counts.data?.overdue, () => setFilter("overdue")],
  ];
  return (
    <>
      <Title>{t("home.today")}</Title>
      <Loadable query={today}>
        <Numbers lines={gate} />
        <Numbers lines={requests} />
      </Loadable>
      {can(me, societyId, "staff") ? (
        <Button label={t("attendance.title")} onPress={() => router.push({ pathname: "/attendance", params: { societyId } })} />
      ) : null}
      <Button label={t("home.raise")} onPress={() => router.push({ pathname: "/requests/new", params: { societyId } })} />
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
    </>
  );
}

const styles = StyleSheet.create({
  line: { minHeight: 48, flexDirection: "row", alignItems: "center", gap: 10 },
});
