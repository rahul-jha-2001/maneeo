import { randomUUID } from "expo-crypto";
import { File } from "expo-file-system";
import * as ImagePicker from "expo-image-picker";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { View } from "react-native";

import { ApiError } from "../api/client";
import type { PhotoLink } from "../api/types";
import { shrink } from "../gate/photos";
import { api } from "../session";
import { Button, ErrorText, Photo, Row } from "../ui";

export type Picked = { key: string; uri: string; uploadedId?: string };

const MAX = 5;

export function PhotoPicker({
  value,
  onChange,
  max = MAX,
}: {
  value: Picked[];
  onChange: (v: Picked[]) => void;
  max?: number;
}) {
  const { t } = useTranslation();
  const [error, setError] = useState<unknown>(null);

  async function add(camera: boolean) {
    setError(null);
    try {
      if (camera && !(await ImagePicker.requestCameraPermissionsAsync()).granted) {
        setError(new ApiError(0, "camera_denied", ""));
        return;
      }
      const options: ImagePicker.ImagePickerOptions = { mediaTypes: ["images"], quality: 0.8 };
      const result = camera
        ? await ImagePicker.launchCameraAsync(options)
        : await ImagePicker.launchImageLibraryAsync(options);
      const asset = result.assets?.[0];
      if (asset) onChange([...value, { key: randomUUID(), uri: await shrink(asset.uri) }]);
    } catch {
      setError(new ApiError(0, "photo_failed", ""));
    }
  }

  return (
    <>
      <Row>
        {value.map((photo) => (
          <View key={photo.key} style={{ gap: 4 }}>
            <Photo uri={photo.uri} label={t("photo.picked")} size={96} />
            <Button
              kind="secondary"
              label={t("common.remove")}
              onPress={() => onChange(value.filter((p) => p.key !== photo.key))}
            />
          </View>
        ))}
      </Row>
      {value.length < max ? (
        <Row>
          <Button grow kind="secondary" icon="camera-outline" label={t("request.camera")} onPress={() => add(true)} />
          <Button grow kind="secondary" icon="image-outline" label={t("request.gallery")} onPress={() => add(false)} />
        </Row>
      ) : null}
      <ErrorText error={error} />
    </>
  );
}

/** Uploads what is not uploaded yet, remembering each, so a retry does not send it twice. */
export async function uploadPhotos(
  societyId: string,
  photos: Picked[],
  purpose: "request" | "notice" | "chat" = "request",
): Promise<string[]> {
  const ids: string[] = [];
  for (const photo of photos) {
    if (!photo.uploadedId) {
      const form = new FormData();
      form.append("file", new File(photo.uri) as unknown as Blob);
      const saved = await api<PhotoLink>(`/api/societies/${societyId}/files`, {
        method: "POST",
        query: { purpose },
        form,
      });
      photo.uploadedId = saved.id;
    }
    ids.push(photo.uploadedId);
  }
  return ids;
}
