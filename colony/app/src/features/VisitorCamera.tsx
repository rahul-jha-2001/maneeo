import { CameraView, useCameraPermissions } from "expo-camera";
import { useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { StyleSheet } from "react-native";

import { keepPhoto } from "../gate/photos";
import { Button, Photo, Row } from "../ui";

function Camera({ onTaken }: { onTaken: (uri: string) => void }) {
  const { t } = useTranslation();
  const [permission, askPermission] = useCameraPermissions();
  const camera = useRef<CameraView>(null);
  const [ready, setReady] = useState(false);
  if (!permission?.granted) return <Button big label={t("gate.allowCamera")} onPress={askPermission} />;
  return (
    <>
      {/* Inside the app: opening the camera app can make a cheap phone close this one. */}
      <CameraView ref={camera} style={styles.camera} onCameraReady={() => setReady(true)} />
      <Button
        big
        label={t("gate.photo")}
        disabled={!ready}
        onPress={async () => {
          const shot = await camera.current?.takePictureAsync({ quality: 0.6 });
          if (shot) onTaken(await keepPhoto(shot.uri));
        }}
      />
    </>
  );
}

/** Every visitor is photographed, so the camera stays open until there is a photo. */
export function VisitorPhoto({ photo, onChange }: { photo: string | null; onChange: (uri: string | null) => void }) {
  const { t } = useTranslation();
  if (!photo) return <Camera onTaken={onChange} />;
  return (
    <Row>
      <Photo uri={photo} label={t("photo.visitor")} size={140} />
      <Button kind="secondary" label={t("gate.retake")} onPress={() => onChange(null)} />
    </Row>
  );
}

const styles = StyleSheet.create({
  camera: { height: 320, borderRadius: 16, overflow: "hidden" },
});
