import { CameraView, useCameraPermissions } from "expo-camera";
import { randomUUID } from "expo-crypto";
import { router, useLocalSearchParams } from "expo-router";
import { useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { StyleSheet, View } from "react-native";

import type { VisitKind } from "../../api/types";
import { toIndianPhone } from "../../auth/AuthProvider";
import { useGate } from "../../gate/context";
import { keepPhoto } from "../../gate/photos";
import { Body, Button, Choices, Field, Muted, Photo, Row, Screen, Title } from "../../ui";

function VisitorCamera({ onTaken }: { onTaken: (uri: string) => void }) {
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

export default function Entry() {
  const { t } = useTranslation();
  const { engine, state } = useGate();
  const { kind } = useLocalSearchParams<{ kind: VisitKind }>();
  const [search, setSearch] = useState("");
  const [flatIds, setFlatIds] = useState<string[]>([]);
  const [details, setDetails] = useState(false);
  const [name, setName] = useState("");
  const [phone, setPhone] = useState("");
  const [vehicle, setVehicle] = useState("");
  const [company, setCompany] = useState("");
  const [party, setParty] = useState(1);
  const [photo, setPhoto] = useState<string | null>(null);
  const [camera, setCamera] = useState(state.data?.visitor_photo_required ?? false);
  const [error, setError] = useState<string | null>(null);
  const [visitId] = useState(randomUUID);

  const flats = state.data?.flats ?? [];
  const needPhoto = state.data?.visitor_photo_required ?? false;
  const plain = (s: string) => s.toLowerCase().replace(/[^\p{L}\p{M}\p{N}]/gu, "");
  const wanted = plain(search);
  const found = wanted
    ? flats
        .filter((f) => plain(f.label).includes(wanted) || f.resident_names.some((n) => plain(n).includes(wanted)))
        .slice(0, 12)
    : [];
  const chosen = flats.filter((f) => flatIds.includes(f.id));
  const toggle = (id: string) =>
    setFlatIds((ids) => (ids.includes(id) ? ids.filter((i) => i !== id) : [...ids, id].slice(0, 20)));

  async function save() {
    setError(null);
    const number = phone.trim() ? toIndianPhone(phone) : null;
    if (phone.trim() && !number) return setError(t("gate.phoneNumberWrong"));
    if (needPhoto && !photo) return setError(t("gate.photoNeeded"));
    try {
      await engine.record(
        [
          {
            visit_id: visitId,
            kind: "arrived",
            visit: {
              kind,
              flat_ids: flatIds,
              visitor_name: name.trim() || null,
              visitor_phone: number,
              vehicle_number: vehicle.trim() || null,
              company: company.trim() || null,
              party_size: party,
              offline: !state.online,
            },
          },
        ],
        photo ?? undefined,
      );
      router.back();
    } catch {
      setError(t("gate.saveFailed"));
    }
  }

  // The next step stays in reach without scrolling.
  const next = (
    <View style={styles.next}>
      {error ? <Body>{error}</Body> : null}
      {details ? (
        <Button big label={t("gate.save")} onPress={save} disabled={needPhoto && !photo} />
      ) : (
        <Button big label={t("common.next")} onPress={() => setDetails(true)} disabled={!flatIds.length} />
      )}
    </View>
  );

  return (
    <Screen bottom={next}>
      <Row>
        <Button kind="secondary" label={t("common.back")} onPress={() => (details ? setDetails(false) : router.back())} />
        <Title>{t(`kind.${kind}`)}</Title>
      </Row>
      {chosen.length ? (
        <Choices big options={chosen.map((f) => ({ value: f.id, label: `${f.label} ✕` }))} value={null} onChange={toggle} />
      ) : null}
      {!details ? (
        <>
          <Field label={t("gate.search")} value={search} onChangeText={setSearch} autoCorrect={false} />
          {found.map((flat) => (
            <Button
              key={flat.id}
              big
              kind={flatIds.includes(flat.id) ? "primary" : "secondary"}
              label={`${flat.label}  ${flat.resident_names.join(", ")}`}
              onPress={() => {
                toggle(flat.id);
                setSearch("");
              }}
            />
          ))}
        </>
      ) : (
        <>
          {photo ? (
            <Row>
              <Photo uri={photo} size={140} />
              <Button kind="secondary" label={t("gate.retake")} onPress={() => { setPhoto(null); setCamera(true); }} />
            </Row>
          ) : camera ? (
            <VisitorCamera onTaken={setPhoto} />
          ) : (
            <Button big kind="secondary" label={t("gate.photo")} onPress={() => setCamera(true)} />
          )}
          {needPhoto && !photo && !camera ? <Muted>{t("gate.photoNeeded")}</Muted> : null}
          <Field label={t("gate.name")} value={name} onChangeText={setName} maxLength={120} />
          {kind === "delivery" || kind === "cab" || kind === "service" ? (
            <Field label={t("gate.company")} value={company} onChangeText={setCompany} maxLength={120} />
          ) : null}
          <Field label={t("gate.vehicle")} value={vehicle} onChangeText={setVehicle} autoCapitalize="characters" maxLength={20} />
          <Field label={t("gate.phone")} value={phone} onChangeText={setPhone} keyboardType="phone-pad" maxLength={15} />
          <Body>{t("gate.party")}</Body>
          <Choices big options={[1, 2, 3, 4, 5, 6].map((n) => ({ value: n, label: String(n) }))} value={party} onChange={setParty} />
        </>
      )}
    </Screen>
  );
}

const styles = StyleSheet.create({
  camera: { height: 320, borderRadius: 16, overflow: "hidden" },
  next: { paddingHorizontal: 16, paddingVertical: 10, gap: 8 },
});
