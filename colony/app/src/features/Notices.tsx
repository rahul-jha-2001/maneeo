import { router } from "expo-router";
import { useTranslation } from "react-i18next";

import type { NoticeOut } from "../api/types";
import { Body, Button, Card, Chip, Muted, Row, Strong } from "../ui";
import { useGet } from "./api";
import { formatTime } from "./format";

export function NoticeCard({ societyId, notice }: { societyId: string; notice: NoticeOut }) {
  const { t } = useTranslation();
  const warn = notice.is_urgent && !notice.is_read;
  return (
    <Card
      tone={warn ? "warn" : undefined}
      onPress={() => router.push({ pathname: "/notices/[id]", params: { id: notice.id, societyId } })}
    >
      <Row>
        {notice.is_read ? null : <Chip tone={warn ? undefined : "warn"} label={t("notifications.new")} />}
        {notice.is_urgent ? <Chip tone="danger" label={t("notice.urgent")} /> : null}
        {notice.withdrawn_at ? <Chip label={t("notice.withdrawn")} /> : null}
      </Row>
      <Strong>{notice.title}</Strong>
      <Body numberOfLines={2}>{notice.body}</Body>
      <Muted>{formatTime(notice.published_at)}</Muted>
    </Card>
  );
}

/** Unread notices on the home screen, and the way to all of them. */
export function NoticeStrip({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  const unread = useGet<{ items: NoticeOut[] }>(
    `/api/societies/${societyId}/notices`,
    { unread: true, limit: 3 },
    60_000,
  );
  return (
    <>
      {unread.data?.items.map((n) => <NoticeCard key={n.id} societyId={societyId} notice={n} />)}
      <Button
        kind="secondary"
        label={t("notice.all")}
        onPress={() => router.push({ pathname: "/notices", params: { societyId } })}
      />
    </>
  );
}
