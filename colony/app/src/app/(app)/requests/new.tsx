import { randomUUID } from "expo-crypto";
import { router, useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import type { CategoryOut, RequestDetail } from "../../../api/types";
import { useGet, useSend } from "../../../features/api";
import { PhotoPicker, uploadPhotos, type Picked } from "../../../features/PhotoPicker";
import { Header } from "../../../features/TopBar";
import { api, useProfiles } from "../../../session";
import { Body, Button, Choices, ErrorText, Field, Loadable, Screen } from "../../../ui";

const COMMON = "common";

export default function NewRequest() {
  const { t } = useTranslation();
  const params = useLocalSearchParams<{
    societyId: string;
    flatId?: string;
    // Set when a chat message is turned into a request.
    messageId?: string;
    text?: string;
  }>();
  const { societyId } = params;
  const { me, profile } = useProfiles();
  const flats = me?.societies.find((s) => s.id === societyId)?.flats ?? [];
  const categories = useGet<CategoryOut[]>(`/api/societies/${societyId}/categories`);
  // Kept for the whole form, so sending again after a lost answer makes no second request.
  const [id] = useState(randomUUID);
  const [place, setPlace] = useState(
    params.flatId ??
      (profile?.kind === "resident" && !params.messageId ? profile.flat.id : COMMON),
  );
  const [location, setLocation] = useState("");
  const [category, setCategory] = useState<string | null>(null);
  const [title, setTitle] = useState(params.text && params.text.length <= 80 ? params.text : "");
  const [description, setDescription] = useState(params.text ?? "");
  const [priority, setPriority] = useState<"normal" | "urgent">("normal");
  const [photos, setPhotos] = useState<Picked[]>([]);

  const send = useSend(async () => {
    const photoIds = await uploadPhotos(societyId, photos);
    await api<RequestDetail>(`/api/societies/${societyId}/requests`, {
      method: "POST",
      body: {
        id,
        flat_id: place === COMMON ? null : place,
        location_note: place === COMMON ? location.trim() : null,
        category_id: category,
        title: title.trim(),
        description: description.trim() || null,
        priority,
        photo_ids: photoIds,
      },
    });
    if (params.messageId)
      // The request exists either way; the group just would not see its number.
      await api(`/api/societies/${societyId}/chat/messages/${params.messageId}/request`, {
        method: "POST",
        body: { request_id: id },
      }).catch(() => undefined);
    router.replace({ pathname: "/requests/[id]", params: { id, societyId } });
  });

  const complete = category && title.trim() && (place !== COMMON || location.trim());

  return (
    <Screen>
      <Header title={t("request.new")} />
      <Body>{t("request.place")}</Body>
      <Choices
        options={[
          ...flats.map((f) => ({ value: f.id, label: f.label })),
          { value: COMMON, label: t("request.common") },
        ]}
        value={place}
        onChange={setPlace}
      />
      {place === COMMON ? (
        <Field label={t("request.location")} value={location} onChangeText={setLocation} maxLength={200} />
      ) : null}
      <Body>{t("request.category")}</Body>
      <Loadable query={categories}>
        <Choices
          options={(categories.data ?? []).filter((c) => c.is_active).map((c) => ({ value: c.id, label: c.name }))}
          value={category}
          onChange={setCategory}
        />
      </Loadable>
      <Field label={t("request.title")} value={title} onChangeText={setTitle} maxLength={200} />
      <Field label={t("request.description")} value={description} onChangeText={setDescription} multiline maxLength={4000} />
      <Body>{t("request.priority")}</Body>
      <Choices
        options={[
          { value: "normal", label: t("request.normal") },
          { value: "urgent", label: t("request.urgent") },
        ]}
        value={priority}
        onChange={setPriority}
      />
      <PhotoPicker value={photos} onChange={setPhotos} />
      <ErrorText error={send.error} />
      <Button big label={t("request.send")} disabled={!complete} onPress={() => send.mutateAsync().catch(() => undefined)} />
    </Screen>
  );
}
