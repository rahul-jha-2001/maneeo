import { useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";

import type { RequestDetail } from "../../../api/types";
import { useGet } from "../../../features/api";
import { formatDate, formatTime } from "../../../features/format";
import { PersonName } from "../../../features/PersonName";
import { RequestActions } from "../../../features/RequestActions";
import { RequestChips } from "../../../features/RequestCard";
import { Header } from "../../../features/TopBar";
import { Body, Card, Loadable, Muted, Photo, Row, Screen, Strong, Title } from "../../../ui";

function Timeline({ societyId, request }: { societyId: string; request: RequestDetail }) {
  const { t } = useTranslation();
  return request.timeline.map((item) => {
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
      <Card key={item.id} tone={item.is_internal ? "warn" : undefined}>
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
              <Photo key={p.id} uri={p.url} />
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
      </Card>
    );
  });
}

export default function RequestScreen() {
  const { t } = useTranslation();
  const { id, societyId } = useLocalSearchParams<{ id: string; societyId: string }>();
  const request = useGet<RequestDetail>(`/api/societies/${societyId}/requests/${id}`, undefined, 20000);
  const data = request.data;
  return (
    <Screen onRefresh={() => void request.refetch()}>
      <Header title={data ? `#${data.number}` : ""} />
      <Loadable query={request}>
        {data ? (
          <>
            <Title>{data.title}</Title>
            <Body>
              {data.place} · {data.category}
            </Body>
            <RequestChips request={data} />
            {data.description ? <Body>{data.description}</Body> : null}
            <Muted>
              <PersonName societyId={societyId} id={data.raised_by_user_id}>
                {t("request.raisedBy", { name: data.raised_by })}
              </PersonName>
            </Muted>
            <Muted>{t("request.due", { date: formatDate(data.due_at) })}</Muted>
            {data.expected_on ? <Muted>{t("request.expected", { date: formatDate(data.expected_on) })}</Muted> : null}
            {data.worker_name ? (
              <Body>
                <PersonName societyId={societyId} id={data.worker_user_id}>
                  {t("request.worker", { name: data.worker_name })}
                </PersonName>
              </Body>
            ) : null}
            <RequestActions societyId={societyId} request={data} />
            <Timeline societyId={societyId} request={data} />
          </>
        ) : null}
      </Loadable>
    </Screen>
  );
}
