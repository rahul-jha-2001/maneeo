import { randomUUID } from "expo-crypto";
import { router, useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import type { CategoryOut, RequestDetail } from "../../../api/types";
import { useGet, useSend } from "../../../features/api";
import { PhotoPicker, uploadPhotos, type Picked } from "../../../features/PhotoPicker";
import { Header } from "../../../features/TopBar";
import { api, useProfiles } from "../../../session";
import { Button, Choices, ErrorText, Field, Label, Loadable, Missing, Screen } from "../../../ui";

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

  // Said only after Send was pressed, and gone as soon as the thing is filled in.
  const [tried, setTried] = useState(false);
  const missing = {
    location: place === COMMON && !location.trim() ? t("request.needLocation") : null,
    category: category ? null : t("request.needCategory"),
    title: title.trim() ? null : t("request.needTitle"),
  };
  const first = missing.location ?? missing.category ?? missing.title;
  const submit = () => {
    setTried(true);
    return first ? undefined : send.mutateAsync().catch(() => undefined);
  };

  return (
    <Screen
      top={<Header title={t("request.new")} />}
      footer={
        <>
          <ErrorText error={send.error} />
          {/* The thing itself may be scrolled out of sight. */}
          <Missing text={tried ? first : null} />
          <Button big label={t("request.send")} onPress={submit} />
        </>
      }
    >
      <Label>{t("request.place")}</Label>
      <Choices
        options={[
          ...flats.map((f) => ({ value: f.id, label: f.label })),
          { value: COMMON, label: t("request.common") },
        ]}
        value={place}
        onChange={setPlace}
      />
      {place === COMMON ? (
        <Field label={t("request.location")} error={tried ? missing.location : null} value={location} onChangeText={setLocation} maxLength={200} />
      ) : null}
      <Label>{t("request.category")}</Label>
      <Loadable query={categories}>
        <Choices
          options={(categories.data ?? []).filter((c) => c.is_active).map((c) => ({ value: c.id, label: c.name }))}
          value={category}
          onChange={setCategory}
        />
      </Loadable>
      <Missing text={tried ? missing.category : null} />
      <Field label={t("request.title")} error={tried ? missing.title : null} value={title} onChangeText={setTitle} maxLength={200} />
      <Field label={t("request.description")} value={description} onChangeText={setDescription} multiline maxLength={4000} />
      <Label>{t("request.priority")}</Label>
      <Choices
        options={[
          { value: "normal", label: t("request.normal") },
          { value: "urgent", label: t("request.urgent") },
        ]}
        value={priority}
        onChange={setPriority}
      />
      <PhotoPicker value={photos} onChange={setPhotos} />
    </Screen>
  );
}
