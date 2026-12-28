import { randomUUID } from "expo-crypto";
import { router, useLocalSearchParams } from "expo-router";
import { useEffect, useState } from "react";
import { useTranslation } from "react-i18next";
import { BackHandler, StyleSheet, View } from "react-native";

import type { VisitKind } from "../../api/types";
import { toIndianPhone } from "../../auth/AuthProvider";
import { GateBanner } from "../../features/GateBits";
import { VisitorPhoto } from "../../features/VisitorCamera";
import { Header } from "../../features/TopBar";
import { useGate } from "../../gate/context";
import { Body, Button, Choices, ErrorText, Field, Muted, Screen } from "../../ui";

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
  const [problem, setProblem] = useState<string | null>(null);
  const [error, setError] = useState<unknown>(null);
  const [visitId] = useState(randomUUID);

  // The phone's own Back does what the Back on screen does: one step, keeping what was entered.
  useEffect(() => {
    if (!details) return;
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      setDetails(false);
      return true;
    });
    return () => sub.remove();
  }, [details]);

  const flats = state.data?.flats ?? [];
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
    setProblem(null);
    const number = phone.trim() ? toIndianPhone(phone) : null;
    if (phone.trim() && !number) return setProblem(t("gate.phoneNumberWrong"));
    if (!photo) return setProblem(t("gate.photoNeeded"));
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
            },
          },
        ],
        photo,
      );
      router.back();
    } catch (e) {
      // What was typed stays, so the guard only has to press Save again.
      setError(e);
    }
  }

  // The next step stays in reach without scrolling.
  const next = (
    <View style={styles.next}>
      {problem ? <Body>{problem}</Body> : null}
      <ErrorText error={error} />
      {details ? (
        <Button big label={t("gate.save")} onPress={save} disabled={!photo || !state.online} />
      ) : (
        <Button big label={t("common.next")} onPress={() => setDetails(true)} disabled={!flatIds.length} />
      )}
    </View>
  );

  return (
    <Screen bottom={next}>
      {state.online ? null : <GateBanner />}
      <Header title={t(`kind.${kind}`)} onBack={() => (details ? setDetails(false) : router.back())} />
      {chosen.length ? (
        <Choices big options={chosen.map((f) => ({ value: f.id, label: `${f.label} ✕` }))} value={null} onChange={toggle} />
      ) : null}
      {!details ? (
        <>
          <Field label={t("gate.search")} value={search} onChangeText={setSearch} autoCorrect={false} autoFocus />
          {found.map((flat) => (
            <Button
              key={flat.id}
              big
              kind={flatIds.includes(flat.id) ? "primary" : "secondary"}
              label={`${flat.label}  ${flat.resident_names.join(", ")}`}
              onPress={() => {
                toggle(flat.id);
                setSearch("");
                // One flat is the usual case; a delivery often has several.
                if (kind !== "delivery" && !flatIds.length) setDetails(true);
              }}
            />
          ))}
        </>
      ) : (
        <>
          <VisitorPhoto photo={photo} onChange={setPhoto} />
          {photo ? null : <Muted>{t("gate.photoNeeded")}</Muted>}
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
  next: { paddingHorizontal: 16, paddingVertical: 10, gap: 8 },
});
