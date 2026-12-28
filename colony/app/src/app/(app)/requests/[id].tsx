import { useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";
import { StyleSheet, View } from "react-native";

import type { RequestDetail } from "../../../api/types";
import { useGet } from "../../../features/api";
import { formatDate, formatTime } from "../../../features/format";
import { openPerson, PersonName } from "../../../features/PersonName";
import { RequestActions } from "../../../features/RequestActions";
import { RequestChips } from "../../../features/RequestCard";
import { Header } from "../../../features/TopBar";
import { useProfiles } from "../../../session";
import { Body, Group, Line, Loadable, Muted, Photo, Row, Screen, Section, Strong, Title } from "../../../ui";
import { radius, usePalette } from "../../../ui/theme";

function Timeline({ societyId, request }: { societyId: string; request: RequestDetail }) {
  const { t } = useTranslation();
  const p = usePalette();
  const items = [...request.timeline].reverse();
  return items.map((item, i) => {
    const by = item.by === "System" ? t("request.system") : item.by;
    const what =
      item.kind === "assigned"
        ? t("request.assigned_to", { name: item.worker_name ?? "" })
        : item.kind === "status" && item.to_status
          ? t(`request.status.${item.to_status}`)
          : item.kind === "created"
            ? t("request.created")
            : item.kind === "reopened"
              ? t("request.reopened")
              : item.kind === "rated"
                ? t("request.rated")
                : null;
    return (
      <View key={item.id} style={styles.event}>
        <View style={styles.rail}>
          <View style={[styles.dot, { backgroundColor: i === 0 ? p.accent : p.muted }]} />
          {i < items.length - 1 ? <View style={[styles.thread, { backgroundColor: p.line }]} /> : null}
        </View>
        <View style={[styles.said, item.is_internal && [styles.internal, { backgroundColor: p.warn }]]}>
        {what ? (
          <Strong>
            <PersonName societyId={societyId} id={item.kind === "assigned" ? item.worker_user_id : null}>
              {what}
            </PersonName>
          </Strong>
        ) : null}
        {item.is_internal ? <Muted>{t("request.internal")}</Muted> : null}
        {item.note ? <Body>{item.note}</Body> : null}
        {item.photos.length ? (
          <Row>
            {item.photos.map((p) => (
              <Photo key={p.id} uri={p.url} label={t("photo.request")} />
            ))}
          </Row>
        ) : null}
        <Muted>
          <PersonName societyId={societyId} id={item.by_user_id}>
            {by}
          </PersonName>
          {" · "}
          {formatTime(item.at)}
        </Muted>
        </View>
      </View>
    );
  });
}

export default function RequestScreen() {
  const { t } = useTranslation();
  const { id, societyId } = useLocalSearchParams<{ id: string; societyId: string }>();
  const request = useGet<RequestDetail>(`/api/societies/${societyId}/requests/${id}`, undefined, 20000);
  const { me } = useProfiles();
  const data = request.data;
  const person = (who: string | null) => (who ? () => openPerson(societyId, who) : undefined);
  return (
    <Screen onRefresh={() => void request.refetch()}>
      <Header title={data ? `#${data.number}` : ""} />
      <Loadable query={request}>
        {data ? (
          <>
            <Title>{data.title}</Title>
            <Row>
              <RequestChips request={data} />
            </Row>
            {data.description ? <Body>{data.description}</Body> : null}
            <Group>
              <Line icon="map-marker-outline">
                <Body>
                  {data.place} · {data.category}
                </Body>
              </Line>
              {data.worker_name && data.worker_user_id !== me?.user.id ? (
                <Line icon="account-hard-hat-outline" onPress={person(data.worker_user_id)}>
                  <Body>{t("request.worker", { name: data.worker_name })}</Body>
                </Line>
              ) : null}
              <Line icon="account-outline" onPress={person(data.raised_by_user_id)}>
                <Body>{t("request.raisedBy", { name: data.raised_by })}</Body>
              </Line>
              <Line icon="calendar-clock-outline">
                <Body>{t("request.due", { date: formatDate(data.due_at) })}</Body>
                {data.expected_on ? <Muted>{t("request.expected", { date: formatDate(data.expected_on) })}</Muted> : null}
              </Line>
            </Group>
            <RequestActions societyId={societyId} request={data}>
              <Section title={t("request.history")} />
              <Timeline societyId={societyId} request={data} />
            </RequestActions>
          </>
        ) : null}
      </Loadable>
    </Screen>
  );
}

const styles = StyleSheet.create({
  // The page's gap would break the thread between two events.
  event: { flexDirection: "row", gap: 12, marginTop: -12 },
  rail: { width: 12, alignItems: "center" },
  dot: { width: 10, height: 10, borderRadius: radius.full, marginTop: 7 },
  thread: { width: 2, flex: 1, marginTop: 4, marginBottom: -3 },
  said: { flex: 1, gap: 2, paddingBottom: 20 },
  internal: { padding: 10, marginBottom: 12, borderRadius: radius.small },
});
