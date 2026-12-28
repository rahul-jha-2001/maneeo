import { router } from "expo-router";
import { useTranslation } from "react-i18next";

import type { RequestSummary } from "../api/types";
import { Body, Card, Chip, Muted, Row, Strong } from "../ui";
import { formatDate } from "./format";

/** Green means finished, amber means held up; the rest is only said. */
export const statusTone = (status: RequestSummary["status"]) =>
  status === "done" ? "soft" : status === "waiting" ? "warn" : undefined;

export function RequestChips({ request }: { request: RequestSummary }) {
  const { t } = useTranslation();
  return (
    <Row>
      <Chip label={t(`request.status.${request.status}`)} tone={statusTone(request.status)} />
      {request.waiting_for ? <Chip label={t(`request.waiting.${request.waiting_for}`)} /> : null}
      {request.priority === "urgent" ? <Chip label={t("request.urgent")} tone="warn" /> : null}
      {request.is_overdue ? <Chip label={t("request.overdue")} tone="danger" /> : null}
    </Row>
  );
}

export function RequestCard({ societyId, request }: { societyId: string; request: RequestSummary }) {
  const { t } = useTranslation();
  return (
    <Card
      onPress={() =>
        router.push({ pathname: "/requests/[id]", params: { id: request.id, societyId } })
      }
    >
      <Strong>
        #{request.number} · {request.place}
      </Strong>
      <Body>{request.title}</Body>
      <RequestChips request={request} />
      <Muted>
        {request.category} · {t("request.due", { date: formatDate(request.due_at) })}
        {request.expected_on ? ` · ${t("request.expected", { date: formatDate(request.expected_on) })}` : ""}
      </Muted>
    </Card>
  );
}
