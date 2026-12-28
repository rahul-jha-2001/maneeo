import { useQueryClient } from "@tanstack/react-query";
import { useLocalSearchParams } from "expo-router";
import { useEffect } from "react";
import { useTranslation } from "react-i18next";
import { Alert } from "react-native";

import type { NoticeOut } from "../../../api/types";
import { useGet, useSend } from "../../../features/api";
import { formatTime } from "../../../features/format";
import { Header } from "../../../features/TopBar";
import { api } from "../../../session";
import { Body, Button, Card, Chip, ErrorText, Loadable, Muted, Photo, Row, Screen, Title } from "../../../ui";

export default function Notice() {
  const { t } = useTranslation();
  const client = useQueryClient();
  const { id, societyId } = useLocalSearchParams<{ id: string; societyId: string }>();
  const path = `/api/societies/${societyId}/notices/${id}`;
  const query = useGet<NoticeOut>(path);
  const notice = query.data;
  const withdraw = useSend(() => api(`${path}/withdraw`, { method: "POST" }));
  const confirmWithdraw = () =>
    Alert.alert(t("notice.withdraw"), t("common.confirm"), [
      { text: t("common.no"), style: "cancel" },
      { text: t("common.yes"), style: "destructive", onPress: () => void withdraw.mutateAsync().catch(() => undefined) },
    ]);

  // Opening a notice is reading it. A failure only means it stays marked as new.
  const unread = notice ? !notice.is_read : false;
  useEffect(() => {
    if (!unread) return;
    api(`${path}/read`, { method: "POST" }).then(
      () => client.invalidateQueries({ queryKey: [`/api/societies/${societyId}/notices`] }),
      () => undefined,
    );
  }, [unread, path, societyId, client]);

  return (
    <Screen onRefresh={() => void query.refetch()}>
      <Header title={t("notice.title")} />
      <Loadable query={query}>
        {notice ? (
          <Card>
            <Row>
              {notice.is_urgent ? <Chip tone="danger" label={t("notice.urgent")} /> : null}
              {notice.withdrawn_at ? <Chip label={t("notice.withdrawn")} /> : null}
              {notice.blocks.length ? (
                <Chip label={t("notice.blocks", { names: notice.blocks.join(", ") })} />
              ) : null}
            </Row>
            <Title>{notice.title}</Title>
            <Body selectable>{notice.body}</Body>
            {notice.photos.map((photo) => (
              <Photo key={photo.id} uri={photo.url} label={t("photo.notice")} size={240} />
            ))}
            <Muted>
              {notice.posted_by} · {formatTime(notice.published_at)}
            </Muted>
          </Card>
        ) : null}
      </Loadable>
      {notice?.can_manage && !notice.withdrawn_at ? (
        <Button kind="secondary" label={t("notice.withdraw")} onPress={confirmWithdraw} />
      ) : null}
      <ErrorText error={withdraw.error} />
    </Screen>
  );
}
