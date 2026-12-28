import { useQueryClient } from "@tanstack/react-query";
import { router } from "expo-router";
import { useTranslation } from "react-i18next";

import type { NotificationOut } from "../../api/types";
import { usePages, useSend } from "../../features/api";
import { formatTime } from "../../features/format";
import { hrefFor } from "../../features/links";
import { Header } from "../../features/TopBar";
import { parseLink } from "../../push";
import { api } from "../../session";
import { Body, Button, Card, Chip, Loadable, Muted, Screen, Strong } from "../../ui";

export default function Notifications() {
  const { t } = useTranslation();
  const list = usePages<NotificationOut>("/api/me/notifications");
  const readAll = useSend(() => api("/api/me/notifications/read-all", { method: "POST" }));

  const client = useQueryClient();

  function open(item: NotificationOut) {
    // Not waited for: the page opens whether or not the server hears that it was read.
    if (!item.read_at)
      api(`/api/me/notifications/${item.id}/read`, { method: "POST" }).then(
        () =>
          Promise.all(
            ["/api/me/notifications", "/api/me/notifications/unread"].map((path) =>
              client.invalidateQueries({ queryKey: [path] }),
            ),
          ),
        () => undefined,
      );
    const link = parseLink({ society_id: item.society_id, ...item.link });
    if (link) router.push(hrefFor(link));
  }

  return (
    <Screen onRefresh={() => void list.refetch()}>
      <Header title={t("home.notifications")} />
      <Button kind="secondary" label={t("notifications.readAll")} onPress={() => readAll.mutateAsync().catch(() => undefined)} />
      <Loadable query={list} empty={!list.items.length}>
        {list.items.map((item) => (
          <Card key={item.id} onPress={() => open(item)}>
            {item.read_at ? null : <Chip tone="warn" label={t("notifications.new")} />}
            <Strong>{item.title}</Strong>
            <Body>{item.body}</Body>
            <Muted>{formatTime(item.created_at)}</Muted>
          </Card>
        ))}
        {list.hasNextPage ? (
          <Button kind="secondary" label={t("common.more")} onPress={() => list.fetchNextPage()} />
        ) : null}
      </Loadable>
    </Screen>
  );
}
