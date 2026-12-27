import { CameraView, useCameraPermissions } from "expo-camera";
import { router } from "expo-router";
import { useEffect, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { StyleSheet } from "react-native";

import { enrol } from "../gate/runtime";
import { useSession } from "../session";
import { Button, ErrorText, Field, Muted, Screen, Title } from "../ui";
import { LanguageChoice } from "./login";

export default function GateSetup() {
  const { t } = useTranslation();
  const { becameGatePhone } = useSession();
  const [permission, askPermission] = useCameraPermissions();
  const [code, setCode] = useState("");
  const [error, setError] = useState<unknown>(null);
  const busy = useRef(false);
  const [done, setDone] = useState(false);

  // Only after the next render do the gate screens exist to go to.
  useEffect(() => {
    if (done) router.replace("/gate");
  }, [done]);

  async function register(value: string) {
    // The camera reports the same code many times a second, and it works only once.
    if (busy.current || !value.trim()) return;
    busy.current = true;
    setError(null);
    try {
      becameGatePhone(await enrol(value));
      setDone(true);
    } catch (e) {
      setError(e);
      setTimeout(() => {
        busy.current = false;
      }, 3000);
    }
  }

  return (
    <Screen>
      <Title>{t("gate.setupTitle")}</Title>
      <LanguageChoice />
      <Muted>{t("gate.setupHint")}</Muted>
      {permission?.granted ? (
        <CameraView
          style={styles.camera}
          barcodeScannerSettings={{ barcodeTypes: ["qr"] }}
          onBarcodeScanned={({ data }) => void register(data)}
        />
      ) : (
        <Button label={t("gate.allowCamera")} onPress={askPermission} />
      )}
      <Field label={t("gate.typeCode")} value={code} onChangeText={setCode} autoCapitalize="none" autoCorrect={false} />
      <Button big label={t("gate.register")} onPress={() => register(code)} />
      <ErrorText error={error} />
      <Button kind="secondary" label={t("common.back")} onPress={() => router.replace("/")} />
    </Screen>
  );
}

const styles = StyleSheet.create({ camera: { height: 320, borderRadius: 16, overflow: "hidden" } });
