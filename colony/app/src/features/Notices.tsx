import { router } from "expo-router";
import { useTranslation } from "react-i18next";

import type { NoticeOut } from "../api/types";
import { Body, Card, Chip, Group, Line, Muted, Row, Section, Strong } from "../ui";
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
      {notice.is_read && !notice.is_urgent && !notice.withdrawn_at ? null : (
      <Row>
        {notice.is_read ? null : <Chip tone={warn ? undefined : "warn"} label={t("notifications.new")} />}
        {notice.is_urgent ? <Chip tone="danger" label={t("notice.urgent")} /> : null}
        {notice.withdrawn_at ? <Chip label={t("notice.withdrawn")} /> : null}
      </Row>
      )}
      <Strong>{notice.title}</Strong>
      <Muted numberOfLines={2}>{notice.body}</Muted>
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
  const all = () => router.push({ pathname: "/notices", params: { societyId } });
  if (!unread.data?.items.length)
    return (
      <Group>
        <Line icon="bullhorn-outline" onPress={all}>
          <Body>{t("notice.all")}</Body>
        </Line>
      </Group>
    );
  return (
    <>
      <Section title={t("notice.title")} link={{ label: t("home.seeAll"), onPress: all }} />
      {unread.data.items.map((n) => (
        <NoticeCard key={n.id} societyId={societyId} notice={n} />
      ))}
    </>
  );
}
