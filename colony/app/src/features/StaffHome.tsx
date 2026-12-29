import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Pressable, StyleSheet } from "react-native";

import type { GateToday, RequestCounts, RequestSummary } from "../api/types";
import { can } from "../home/access";
import { useProfiles } from "../session";
import { Body, Button, Choices, Group, Icon, Line, Loadable, Section, Strong } from "../ui";
import { usePalette } from "../ui/theme";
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
      <Group>
        {list.items.map((r) => (
          <RequestCard key={r.id} societyId={societyId} request={r} />
        ))}
      </Group>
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
      <Section title={t("home.jobs", { count: jobs.items.length })} />
      <RequestList societyId={societyId} query={query} />
    </>
  );
}

export function SecretaryHome({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  return (
    <>
      <Section title={t("home.blockRequests")} />
      <RequestList societyId={societyId} query={{ view: "block", status: [...OPEN, "done"], sort: "due" }} />
    </>
  );
}

type StatLine = [label: string, value: number | undefined, open: () => void];

function Numbers({ lines }: { lines: StatLine[] }) {
  const p = usePalette();
  return (
    <Group>
      {lines.map(([label, value, open]) => (
        <Pressable key={label} accessibilityRole="button" onPress={open} style={({ pressed }) => [styles.line, pressed && { backgroundColor: p.raised }]}>
          <Body style={{ flex: 1 }}>{label}</Body>
          <Strong>{value ?? "–"}</Strong>
          <Icon name="chevron-right" />
        </Pressable>
      ))}
    </Group>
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
  const gate: StatLine[] = [
    [t("home.entriesToday"), today.data?.entries_today, register()],
    [t("home.insideNow"), today.data?.inside_now, register()],
    [t("home.waitingNow"), today.data?.waiting_now, register()],
    [t("home.flaggedToday"), today.data?.flagged_today, register("1")],
  ];
  const requests: StatLine[] = [
    [t("home.queued"), counts.data?.queued, () => setFilter("queued")],
    [t("home.inProgress"), counts.data?.in_progress, () => setFilter("open")],
    [t("home.overdue"), counts.data?.overdue, () => setFilter("overdue")],
  ];
  return (
    <>
      {can(me, societyId, "gate_entry") ? (
        <Group>
          <Line
            icon="boom-gate-outline"
            onPress={() => router.push({ pathname: "/gate", params: { societyId } })}
          >
            <Strong>{t("home.gateEntry")}</Strong>
          </Line>
        </Group>
      ) : null}
      <Section title={t("home.today")} />
      <Loadable query={today}>
        <Numbers lines={gate} />
        <Numbers lines={requests} />
      </Loadable>
      {can(me, societyId, "staff") ? (
        <Button kind="secondary" icon="calendar-check-outline" label={t("attendance.title")} onPress={() => router.push({ pathname: "/attendance", params: { societyId } })} />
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
    </>
  );
}

const styles = StyleSheet.create({
  line: { minHeight: 48, flexDirection: "row", alignItems: "center", gap: 10, paddingHorizontal: 14 },
});
