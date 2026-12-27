import { router, useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";
import { View } from "react-native";

import type { ChannelOut } from "../../../api/types";
import { useGet } from "../../../features/api";
import { channelName } from "../../../features/chat";
import { formatTime } from "../../../features/format";
import { Header, ResidentBar } from "../../../features/TopBar";
import { Card, Chip, Loadable, Muted, Row, Screen, Strong } from "../../../ui";

export default function Groups() {
  const { t } = useTranslation();
  const { societyId } = useLocalSearchParams<{ societyId: string }>();
  const list = useGet<ChannelOut[]>(`/api/societies/${societyId}/chat/channels`, undefined, 15_000);
  return (
    <Screen onRefresh={() => void list.refetch()} bottom={<ResidentBar />}>
      <Header title={t("chat.title")} />
      <Loadable query={list} empty={!list.data?.length}>
        {list.data?.map((channel) => (
          <Card
            key={channel.id}
            onPress={() =>
              router.push({ pathname: "/chat/[id]", params: { id: channel.id, societyId } })
            }
          >
            <Row>
              <View style={{ flex: 1 }}>
                <Strong>{channelName(t, channel)}</Strong>
              </View>
              {channel.unread ? (
                <Chip tone="warn" label={t("chat.unread", { count: channel.unread })} />
              ) : null}
            </Row>
            {channel.last_at ? (
              <>
                <Muted numberOfLines={1}>
                  {channel.last_sender}: {channel.last_text ?? t("chat.photo")}
                </Muted>
                <Muted>{formatTime(channel.last_at)}</Muted>
              </>
            ) : (
              <Muted>{t("chat.empty")}</Muted>
            )}
          </Card>
        ))}
      </Loadable>
    </Screen>
  );
}
