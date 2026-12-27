import { useInfiniteQuery, useQueryClient } from "@tanstack/react-query";
import { randomUUID } from "expo-crypto";
import { useIsFocused, useLocalSearchParams } from "expo-router";
import { useEffect, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { FlatList, KeyboardAvoidingView, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";

import type { ChannelOut, MessageOut, MessagePage } from "../../../api/types";
import { useGet, useSend } from "../../../features/api";
import { channelName } from "../../../features/chat";
import { ChatMessage } from "../../../features/ChatMessage";
import { formatTime } from "../../../features/format";
import { PhotoPicker, uploadPhotos, type Picked } from "../../../features/PhotoPicker";
import { Header } from "../../../features/TopBar";
import { api } from "../../../session";
import { Button, ErrorText, Field, Loadable, Muted, Row } from "../../../ui";
import { usePalette } from "../../../ui/theme";

export default function Group() {
  const { t } = useTranslation();
  const p = usePalette();
  const client = useQueryClient();
  const focused = useIsFocused();
  const { id, societyId } = useLocalSearchParams<{ id: string; societyId: string }>();
  const channels = `/api/societies/${societyId}/chat/channels`;
  const channel = useGet<ChannelOut[]>(channels, undefined, 15_000).data?.find((c) => c.id === id);
  const query = useInfiniteQuery({
    queryKey: [`${channels}/${id}/messages`],
    queryFn: ({ pageParam }) =>
      api<MessagePage>(`${channels}/${id}/messages`, { query: { before: pageParam } }),
    initialPageParam: null as number | null,
    getNextPageParam: (last) => last.older ?? undefined,
    refetchInterval: focused ? 5000 : false,
  });
  // Newest first: the list is drawn upside down, so it starts at the bottom.
  const messages = query.data?.pages.flatMap((page) => [...page.items].reverse()) ?? [];
  const [opened, setOpened] = useState<string | null>(null);
  const [replyTo, setReplyTo] = useState<MessageOut | null>(null);
  const [menu, setMenu] = useState(false);

  const newest = messages[0]?.seq ?? 0;
  const marked = useRef(0);
  useEffect(() => {
    if (!focused || newest <= marked.current) return;
    marked.current = newest;
    api(`${channels}/${id}/read`, { method: "POST", body: { seq: newest } }).then(
      () => client.invalidateQueries({ queryKey: [channels] }),
      () => {
        marked.current = 0; // tried again with the next refresh
      },
    );
  }, [focused, newest, channels, id, client]);

  const change = useSend(
    ({ path, method, body }: { path: string; method: "PUT" | "PATCH"; body: object }) =>
      api(`${channels}/${id}${path}`, { method, body }),
  );
  const apply = (path: string, method: "PUT" | "PATCH", body: object) =>
    change.mutateAsync({ path, method, body }).then(() => setMenu(false), () => undefined);

  return (
    <SafeAreaView style={{ flex: 1, backgroundColor: p.bg }}>
      <KeyboardAvoidingView behavior="padding" style={{ flex: 1, paddingHorizontal: 16 }}>
        <Header
          title={channel ? channelName(t, channel) : t("chat.title")}
          action={
            channel ? (
              <Button
                kind="secondary"
                label={menu ? t("common.done") : t("chat.menu")}
                onPress={() => setMenu(!menu)}
              />
            ) : null
          }
        />
        {channel && menu ? (
          <View style={{ gap: 6, paddingVertical: 6 }}>
            <Button
              kind="secondary"
              label={t(channel.is_muted ? "chat.unmute" : "chat.mute")}
              onPress={() => apply("/mute", "PUT", { is_muted: !channel.is_muted })}
            />
            {channel.is_moderator ? (
              <Button
                kind="secondary"
                label={t(channel.who_can_post === "everyone" ? "chat.onlyOffice" : "chat.everyoneCanPost")}
                onPress={() =>
                  apply("", "PATCH", {
                    who_can_post: channel.who_can_post === "everyone" ? "moderators" : "everyone",
                  })
                }
              />
            ) : null}
            <ErrorText error={change.error} />
          </View>
        ) : null}
        <View style={{ flex: 1 }}>
          <Loadable query={query} empty={!messages.length}>
            <FlatList
              inverted
              data={messages}
              keyExtractor={(m) => m.id}
              keyboardShouldPersistTaps="handled"
              renderItem={({ item }) =>
                channel ? (
                  <ChatMessage
                    societyId={societyId}
                    channel={channel}
                    message={item}
                    open={opened === item.id}
                    onToggle={() => setOpened(opened === item.id ? null : item.id)}
                    onReply={() => {
                      setReplyTo(item);
                      setOpened(null);
                    }}
                  />
                ) : null
              }
              ListFooterComponent={
                query.hasNextPage ? (
                  <Button
                    kind="secondary"
                    label={t("chat.earlier")}
                    onPress={() => query.fetchNextPage()}
                  />
                ) : undefined
              }
            />
          </Loadable>
        </View>
        {channel?.can_post ? (
          <Composer
            societyId={societyId}
            path={`${channels}/${id}/messages`}
            replyTo={replyTo}
            onClearReply={() => setReplyTo(null)}
            // Say who can read it until this person has written here once.
            warn={!messages.some((m) => m.is_mine)}
          />
        ) : channel ? (
          <Muted>
            {channel.silenced_until
              ? t("chat.silenced", { until: formatTime(channel.silenced_until) })
              : t("chat.moderatorsOnly")}
          </Muted>
        ) : null}
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

function Composer({
  societyId,
  path,
  replyTo,
  onClearReply,
  warn,
}: {
  societyId: string;
  path: string;
  replyTo: MessageOut | null;
  onClearReply: () => void;
  warn: boolean;
}) {
  const { t } = useTranslation();
  // The same id until the server has it, so sending again never posts twice.
  const [id, setId] = useState(randomUUID);
  const [text, setText] = useState("");
  const [photos, setPhotos] = useState<Picked[]>([]);
  const [adding, setAdding] = useState(false);
  const send = useSend(async () => {
    const [photo] = await uploadPhotos(societyId, photos, "chat");
    await api(path, {
      method: "POST",
      body: { id, body: text.trim() || null, photo_id: photo ?? null, reply_to_id: replyTo?.id ?? null },
    });
    setId(randomUUID());
    setText("");
    setPhotos([]);
    setAdding(false);
    onClearReply();
  });
  return (
    <View style={{ gap: 6, paddingVertical: 8 }}>
      {warn ? <Muted>{t("chat.officeReads")}</Muted> : null}
      {replyTo ? (
        <Row>
          <View style={{ flex: 1 }}>
            <Muted numberOfLines={1}>{t("chat.replyingTo", { name: replyTo.sender })}</Muted>
          </View>
          <Button kind="secondary" label={t("common.cancel")} onPress={onClearReply} />
        </Row>
      ) : null}
      {adding || photos.length ? <PhotoPicker value={photos} onChange={setPhotos} max={1} /> : null}
      <Field label={t("chat.write")} value={text} onChangeText={setText} maxLength={4000} multiline style={{ minHeight: 48, maxHeight: 120 }} />
      <ErrorText error={send.error} />
      <Row>
        <Button grow kind="secondary" label={t("chat.photo")} onPress={() => setAdding(!adding)} />
        <Button
          grow
          label={t("chat.send")}
          disabled={!text.trim() && !photos.length}
          onPress={() => send.mutateAsync().catch(() => undefined)}
        />
      </Row>
    </View>
  );
}
