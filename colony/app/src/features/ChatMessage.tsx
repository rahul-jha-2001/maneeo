import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert, Pressable, View } from "react-native";

import type { ChannelOut, MessageOut } from "../api/types";
import { api } from "../session";
import { Body, Button, Choices, ErrorText, Muted, Photo, Strong } from "../ui";
import { radius, usePalette } from "../ui/theme";
import { useSend } from "./api";
import { steadyUrl } from "./chat";
import { formatTime } from "./format";

type Props = {
  societyId: string;
  channel: ChannelOut;
  message: MessageOut;
  open: boolean;
  onToggle: () => void;
  onReply: () => void;
};

/** One message. A tap opens what can be done with it. */
export function ChatMessage({ societyId, channel, message, open, onToggle, onReply }: Props) {
  const { t } = useTranslation();
  const p = usePalette();
  const quiet = message.is_removed || message.is_hidden;
  return (
    <View style={{ alignItems: message.is_mine ? "flex-end" : "flex-start", marginVertical: 4 }}>
      <Pressable
        accessibilityRole="button"
        disabled={quiet}
        onPress={onToggle}
        style={{
          maxWidth: "88%",
          padding: 10,
          gap: 4,
          borderRadius: radius.small,
          borderWidth: 1,
          borderColor: p.line,
          backgroundColor: message.is_mine ? p.soft : p.card,
        }}
      >
        {!message.is_mine && !message.is_hidden ? (
          <Strong>
            {message.sender}
            {message.sender_is_office ? ` · ${t("chat.office")}` : ""}
          </Strong>
        ) : null}
        {message.reply_to ? (
          <View style={{ borderLeftWidth: 3, borderLeftColor: p.accent, paddingLeft: 8 }}>
            <Muted>{message.reply_to.sender}</Muted>
            <Muted numberOfLines={2}>{message.reply_to.text ?? "…"}</Muted>
          </View>
        ) : null}
        {quiet ? <Muted>{t(message.is_removed ? "chat.removed" : "chat.hidden")}</Muted> : null}
        {message.photo ? <Photo uri={steadyUrl(message.photo)} size={200} /> : null}
        {message.body ? <Body>{message.body}</Body> : null}
        {message.request_number ? (
          <Strong>{t("chat.requestMade", { number: message.request_number })}</Strong>
        ) : null}
        <Muted>{formatTime(message.created_at)}</Muted>
      </Pressable>
      {open && !quiet ? (
        <Actions
          societyId={societyId}
          channel={channel}
          message={message}
          onDone={onToggle}
          onReply={onReply}
        />
      ) : null}
    </View>
  );
}

const REASONS = ["rude", "spam", "private", "other"] as const;

function Actions({
  societyId,
  channel,
  message,
  onDone,
  onReply,
}: Pick<Props, "societyId" | "channel" | "message" | "onReply"> & { onDone: () => void }) {
  const { t } = useTranslation();
  const [reporting, setReporting] = useState(false);
  const base = `/api/societies/${societyId}/chat`;
  const act = useSend((call: () => Promise<unknown>) => call());
  const run = (call: () => Promise<unknown>, after = onDone) =>
    act.mutateAsync(call).then(after, () => undefined);
  const post = (path: string, body?: object) => () => api(`${base}${path}`, { method: "POST", body });
  const ask = (title: string, body: string, call: () => Promise<unknown>) =>
    Alert.alert(title, body, [
      { text: t("common.cancel"), style: "cancel" },
      { text: title, style: "destructive", onPress: () => void run(call) },
    ]);

  if (reporting)
    return (
      <View style={{ gap: 6, paddingVertical: 6 }}>
        <Choices
          options={REASONS.map((r) => ({ value: r, label: t(`chat.reasons.${r}`) }))}
          value={null}
          onChange={(reason) =>
            void run(post(`/messages/${message.id}/report`, { reason: t(`chat.reasons.${reason}`) }), () => {
              Alert.alert(t("chat.reported"));
              onDone();
            })
          }
        />
        <ErrorText error={act.error} />
      </View>
    );
  return (
    <View style={{ gap: 6, paddingVertical: 6 }}>
      {channel.can_post ? <Button label={t("chat.reply")} onPress={onReply} /> : null}
      {message.request_number ? null : (
        <Button
          kind="secondary"
          label={t("chat.makeRequest")}
          onPress={() =>
            router.push({
              pathname: "/requests/new",
              params: { societyId, messageId: message.id, text: message.body ?? "" },
            })
          }
        />
      )}
      {message.is_mine ? null : (
        <>
          <Button kind="secondary" label={t("chat.report")} onPress={() => setReporting(true)} />
          <Button
            kind="secondary"
            label={t("chat.block_person")}
            onPress={() =>
              ask(
                t("chat.block_person"),
                t("chat.blockWarn", { name: message.sender }),
                post("/blocked-users", { user_id: message.sender_id }),
              )
            }
          />
        </>
      )}
      {message.is_mine || channel.is_moderator ? (
        <Button
          kind="danger"
          label={t("chat.remove")}
          onPress={() => ask(t("chat.remove"), message.body ?? t("chat.photo"), post(`/messages/${message.id}/remove`))}
        />
      ) : null}
      {channel.is_moderator && !message.is_mine && !message.sender_is_office ? (
        <Button
          kind="danger"
          label={t("chat.silence")}
          onPress={() =>
            ask(t("chat.silence"), message.sender, () =>
              api(`${base}/channels/${channel.id}/members/${message.sender_id}/silence`, {
                method: "PUT",
                body: { hours: 24 },
              }),
            )
          }
        />
      ) : null}
      <ErrorText error={act.error} />
    </View>
  );
}
