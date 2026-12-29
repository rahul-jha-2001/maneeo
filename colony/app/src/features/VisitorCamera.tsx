import { CameraView, useCameraPermissions } from "expo-camera";
import { useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { ActivityIndicator, Modal, StyleSheet, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";

import { ApiError } from "../api/client";
import type { PhotoLink } from "../api/types";
import type { PhotoUploadStatus } from "../gate/entryForm";
import { photoForm, shrink } from "../gate/photos";
import { gateCall } from "../gate/queries";
import { Body, Button, ErrorText, Photo, Row, Strong } from "../ui";
import { usePalette } from "../ui/theme";
import { Header } from "./TopBar";

export type VisitorPhotoState = {
  uri: string | null;
  status: PhotoUploadStatus;
  photoId: string | null;
  error: unknown;
};

export function useVisitorPhoto(societyId: string) {
  const [state, setState] = useState<VisitorPhotoState>({
    uri: null,
    status: "idle",
    photoId: null,
    error: null,
  });
  const uploadToken = useRef(0);

  async function upload(uri: string) {
    const token = (uploadToken.current += 1);
    setState({ uri, status: "uploading", photoId: null, error: null });
    try {
      const link = await gateCall<PhotoLink>(`/api/societies/${societyId}/files`, {
        method: "POST",
        query: { purpose: "visitor" },
        form: photoForm(uri),
      });
      if (uploadToken.current !== token) return;
      setState({ uri, status: "uploaded", photoId: link.id, error: null });
    } catch (error) {
      if (uploadToken.current !== token) return;
      setState({ uri, status: "error", photoId: null, error });
    }
  }

  return {
    state,
    capture: async (rawUri: string) => {
      const shrunk = await shrink(rawUri);
      void upload(shrunk);
    },
    retry: () => {
      if (state.uri) void upload(state.uri);
    },
    reset: () => {
      uploadToken.current += 1;
      setState({ uri: null, status: "idle", photoId: null, error: null });
    },
  };
}

/**
 * The camera fills the screen with the button under the thumb. It stays inside the app:
 * opening the camera app can make a cheap phone close this one.
 */
export function VisitorCamera({
  onCaptured,
  online = true,
  autoOpen = false,
}: {
  onCaptured: (rawUri: string) => void | Promise<void>;
  online?: boolean;
  autoOpen?: boolean;
}) {
  const { t } = useTranslation();
  const p = usePalette();
  const [permission, askPermission] = useCameraPermissions();
  const camera = useRef<CameraView>(null);
  const [wanted, setWanted] = useState(autoOpen);
  const [ready, setReady] = useState(false);
  const [taking, setTaking] = useState(false);
  const [error, setError] = useState<unknown>(null);

  function close() {
    setWanted(false);
    setReady(false);
  }

  async function open() {
    setError(null);
    if (!permission?.granted) {
      const res = await askPermission();
      if (!res.granted) {
        setError(new ApiError(0, "camera_denied", ""));
        return;
      }
    }
    setWanted(true);
  }

  async function take() {
    setTaking(true);
    setError(null);
    try {
      const shot = await camera.current?.takePictureAsync({ quality: 0.6 });
      if (!shot) return;
      close();
      await onCaptured(shot.uri);
    } catch {
      setError(new ApiError(0, "photo_failed", ""));
    } finally {
      setTaking(false);
    }
  }

  return (
    <>
      <Button big icon="camera-outline" label={t("gate.photo")} onPress={() => void open()} />
      <ErrorText error={error} />
      {wanted && permission?.granted ? (
        <Modal visible onRequestClose={close}>
          <SafeAreaView style={[styles.fill, { backgroundColor: p.bg }]}>
            <View style={styles.bar}>
              <Header title={t("gate.photoStep")} onBack={close} />
            </View>
            <CameraView ref={camera} style={styles.fill} onCameraReady={() => setReady(true)} />
            <View style={styles.bar}>
              <ErrorText error={error} />
              <Button
                big
                icon="camera-outline"
                label={online ? t("gate.photo") : t("gate.offline")}
                disabled={!ready || taking || !online}
                onPress={() => void take()}
              />
            </View>
          </SafeAreaView>
        </Modal>
      ) : null}
    </>
  );
}

export function VisitorPhotoStatus({
  state,
  online = true,
  onRetry,
  onRetake,
}: {
  state: VisitorPhotoState;
  online?: boolean;
  onRetry: () => void;
  onRetake: () => void;
}) {
  const { t } = useTranslation();
  const p = usePalette();
  if (!state.uri) return null;
  return (
    <View style={styles.statusRow}>
      <Photo uri={state.uri} label={t("photo.visitor")} size={72} />
      <View style={styles.statusBody}>
        {state.status === "uploading" ? (
          <Row>
            <ActivityIndicator size="small" color={p.accent} />
            <Body>{t("gate.photoSending")}</Body>
          </Row>
        ) : null}
        {state.status === "uploaded" ? (
          <Strong style={{ color: p.onSoft }}>{t("gate.photoSaved")}</Strong>
        ) : null}
        {state.status === "error" ? (
          <>
            <Body style={{ color: p.onDangerSoft }}>{t("gate.photoFailed")}</Body>
            <Button
              kind="secondary"
              disabled={!online}
              label={t("common.retry")}
              onPress={onRetry}
            />
          </>
        ) : null}
      </View>
      <Button kind="secondary" label={t("gate.retake")} onPress={onRetake} />
    </View>
  );
}

const styles = StyleSheet.create({
  fill: { flex: 1 },
  bar: { paddingHorizontal: 16, paddingVertical: 12, gap: 8 },
  statusRow: { flexDirection: "row", alignItems: "center", gap: 12 },
  statusBody: { flex: 1, gap: 4 },
});
