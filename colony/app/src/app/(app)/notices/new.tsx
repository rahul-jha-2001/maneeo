import { randomUUID } from "expo-crypto";
import { router, useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import type { BlockOut } from "../../../api/types";
import { useGet, useSend } from "../../../features/api";
import { PhotoPicker, uploadPhotos, type Picked } from "../../../features/PhotoPicker";
import { Header } from "../../../features/TopBar";
import { api, useProfiles } from "../../../session";
import { Body, Button, Choices, ErrorText, Field, Loadable, Screen } from "../../../ui";

const EVERYONE = "everyone";

export default function NewNotice() {
  const { t } = useTranslation();
  const { societyId } = useLocalSearchParams<{ societyId: string }>();
  const { me, profiles } = useProfiles();
  const office = profiles.some((p) => p.societyId === societyId && p.kind === "office");
  const own = me?.societies.find((s) => s.id === societyId)?.roles.map((r) => r.block_id) ?? [];
  const blocks = useGet<BlockOut[]>(`/api/societies/${societyId}/blocks`);
  const allowed = (blocks.data ?? []).filter((b) => office || own.includes(b.id));
  // Kept for the whole form, so sending again after a lost answer posts it once.
  const [id] = useState(randomUUID);
  const [picked, setPicked] = useState<string | null>(null);
  const [title, setTitle] = useState("");
  const [body, setBody] = useState("");
  const [urgent, setUrgent] = useState<"no" | "yes">("no");
  const [photos, setPhotos] = useState<Picked[]>([]);

  const send = useSend(async () => {
    await api(`/api/societies/${societyId}/notices`, {
      method: "POST",
      body: {
        id,
        title: title.trim(),
        body: body.trim(),
        is_urgent: urgent === "yes",
        block_ids: picked === EVERYONE ? [] : [picked],
        photo_ids: await uploadPhotos(societyId, photos, "notice"),
      },
    });
    router.replace({ pathname: "/notices/[id]", params: { id, societyId } });
  });

  return (
    <Screen>
      <Header title={t("notice.new")} />
      <Body>{t("notice.who")}</Body>
      <Loadable query={blocks}>
        <Choices
          options={[
            ...(office ? [{ value: EVERYONE, label: t("notice.everyone") }] : []),
            ...allowed.map((b) => ({ value: b.id, label: t("notice.blocks", { names: b.name }) })),
          ]}
          value={picked}
          onChange={setPicked}
        />
      </Loadable>
      <Field label={t("notice.heading")} value={title} onChangeText={setTitle} maxLength={200} />
      <Field label={t("notice.body")} value={body} onChangeText={setBody} multiline maxLength={4000} />
      <Body>{t("notice.makeUrgent")}</Body>
      <Choices
        options={[
          { value: "no", label: t("common.no") },
          { value: "yes", label: t("common.yes") },
        ]}
        value={urgent}
        onChange={setUrgent}
      />
      <PhotoPicker value={photos} onChange={setPhotos} />
      <ErrorText error={send.error} />
      <Button
        big
        label={t("notice.post")}
        disabled={!picked || !title.trim() || !body.trim()}
        onPress={() => send.mutateAsync().catch(() => undefined)}
      />
    </Screen>
  );
}
