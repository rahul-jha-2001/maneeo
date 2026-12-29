import { useQuery, useQueryClient } from "@tanstack/react-query";
import { randomUUID } from "expo-crypto";
import { router, useLocalSearchParams } from "expo-router";
import { useEffect, useMemo, useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert, BackHandler, Pressable, StyleSheet, Text, View } from "react-native";

import type { GateFlat, KnownVisitorOut, VisitOut } from "../../api/types";
import { toIndianPhone } from "../../auth/AuthProvider";
import { GateBanner } from "../../features/GateBits";
import { Header } from "../../features/TopBar";
import { useVisitorPhoto, VisitorCamera, VisitorPhotoStatus } from "../../features/VisitorCamera";
import {
  CAB_COMPANIES,
  DELIVERY_COMPANIES,
  ENTRY_KINDS,
  entrySubmitState,
  filterFlats,
  isEntryDirty,
  knownVisitorUpdates,
  type EntryKind,
} from "../../gate/entryForm";
import { gateCall, useGateBlocks, useGateDesk, useGateOnline } from "../../gate/queries";
import { useProfiles } from "../../session";
import {
  Body,
  Button,
  Card,
  Choices,
  ErrorText,
  Field,
  IconButton,
  Label,
  Muted,
  Row,
  Screen,
  Strong,
} from "../../ui";
import { radius, type, usePalette } from "../../ui/theme";

type Step = "type" | "flat" | "photo" | "details";

const OTHER_COMPANY = "__other__";

function CollapsedStep({
  label,
  value,
  onChange,
}: {
  label: string;
  value: string;
  onChange: () => void;
}) {
  const { t } = useTranslation();
  return (
    <Card>
      <View style={styles.collapsedRow}>
        <View style={styles.collapsedText}>
          <Muted>{label}</Muted>
          <Strong>{value}</Strong>
        </View>
        <Button kind="secondary" label={t("gate.change")} onPress={onChange} />
      </View>
    </Card>
  );
}

export default function Entry() {
  const { t } = useTranslation();
  const p = usePalette();
  const client = useQueryClient();
  const params = useLocalSearchParams<{ societyId?: string }>();
  const { profile } = useProfiles();
  const societyId = params.societyId ?? profile?.societyId ?? "";
  const online = useGateOnline();
  const desk = useGateDesk(societyId);
  const blocks = useGateBlocks(societyId);
  const photo = useVisitorPhoto(societyId);

  const [visitId] = useState(randomUUID);
  const [openStep, setOpenStep] = useState<Step>("type");
  const [kind, setKind] = useState<EntryKind | null>(null);
  const [selectedBlock, setSelectedBlock] = useState<string | null>(null);
  const [flatSearch, setFlatSearch] = useState("");
  const [flatIds, setFlatIds] = useState<string[]>([]);

  const [phone, setPhone] = useState("");
  const [name, setName] = useState("");
  const [companyChoice, setCompanyChoice] = useState<string | null>(null);
  const [customCompany, setCustomCompany] = useState("");
  const [vehicle, setVehicle] = useState("");
  const [party, setParty] = useState(1);
  const [dismissedKnownPhone, setDismissedKnownPhone] = useState<string | null>(null);
  const [error, setError] = useState<unknown>(null);

  const company =
    kind === "delivery" || kind === "cab"
      ? companyChoice === OTHER_COMPANY
        ? customCompany
        : (companyChoice ?? "")
      : customCompany;

  const dirty = isEntryDirty({
    kind,
    flatIds,
    photoUri: photo.state.uri,
    phone,
    name,
    company,
    vehicle,
    party,
  });

  function confirmLeave() {
    if (!dirty) {
      router.back();
      return;
    }
    Alert.alert(t("gate.leaveEntryTitle"), t("gate.leaveEntryConfirm"), [
      { text: t("gate.stay"), style: "cancel" },
      { text: t("gate.leave"), style: "destructive", onPress: () => router.back() },
    ]);
  }

  useEffect(() => {
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      if (!dirty) return false;
      confirmLeave();
      return true;
    });
    return () => sub.remove();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dirty]);

  const normalizedPhone = toIndianPhone(phone);
  const known = useQuery({
    queryKey: ["gate-known-visitor", societyId, normalizedPhone],
    queryFn: async () => {
      try {
        return await gateCall<KnownVisitorOut>(`/api/societies/${societyId}/gate/known-visitor`, {
          query: { phone: normalizedPhone! },
        });
      } catch {
        return null;
      }
    },
    enabled: Boolean(societyId && normalizedPhone && online),
    retry: false,
    staleTime: 60_000,
  });

  const flats = useMemo(() => desk.data?.flats ?? [], [desk.data?.flats]);
  const blockList = blocks.data ?? [];
  const filteredFlats = useMemo(
    () => filterFlats(flats, selectedBlock, flatSearch).slice(0, 24),
    [flats, selectedBlock, flatSearch],
  );

  const submit = entrySubmitState({
    kind,
    flatIds,
    flats,
    photoUri: photo.state.uri,
    photoStatus: photo.state.status,
    photoId: photo.state.photoId,
    phone,
    online,
  });

  function chooseKind(next: EntryKind) {
    setKind(next);
    setCompanyChoice(null);
    setCustomCompany("");
    if (next !== "guest") setParty(1);
    if (next !== "delivery" && flatIds.length > 1) setFlatIds(flatIds.slice(0, 1));
    setOpenStep(flatIds.length === 0 ? "flat" : photo.state.uri ? "details" : "photo");
  }

  function pickFlat(flat: GateFlat) {
    const already = flatIds.includes(flat.id);
    if (kind === "delivery") {
      setFlatIds((ids) => (already ? ids : [...ids, flat.id].slice(0, 20)));
    } else {
      setFlatIds([flat.id]);
    }
    setFlatSearch("");
    setOpenStep(photo.state.uri ? "details" : "photo");
  }

  function removeFlat(id: string) {
    const next = flatIds.filter((f) => f !== id);
    setFlatIds(next);
    if (next.length === 0) setOpenStep("flat");
  }

  function applyKnownVisitor(data: KnownVisitorOut) {
    const updated = knownVisitorUpdates({
      name,
      company,
      vehicle,
      known: data,
    });
    setName(updated.name);
    setVehicle(updated.vehicle);
    if (kind === "delivery" || kind === "cab") {
      const preset = kind === "delivery" ? DELIVERY_COMPANIES : CAB_COMPANIES;
      if (!company.trim() && updated.company) {
        if ((preset as readonly string[]).includes(updated.company)) {
          setCompanyChoice(updated.company);
        } else {
          setCompanyChoice(OTHER_COMPANY);
          setCustomCompany(updated.company);
        }
      }
    } else {
      setCustomCompany(updated.company);
    }
    setDismissedKnownPhone(normalizedPhone);
  }

  async function save() {
    if (!submit.ready || !kind || !photo.state.photoId) return;
    setError(null);
    try {
      const saved = await gateCall<VisitOut>(`/api/societies/${societyId}/gate/visits`, {
        method: "POST",
        body: {
          id: visitId,
          kind,
          flat_ids: flatIds,
          visitor_name: name.trim() || null,
          visitor_phone: normalizedPhone,
          vehicle_number: vehicle.trim() || null,
          company: company.trim() || null,
          party_size: kind === "guest" ? party : 1,
          photo_id: photo.state.photoId,
        },
      });
      client.setQueryData<VisitOut[]>(["gate-visits", societyId], (old) =>
        old ? [saved, ...old.filter((v) => v.id !== saved.id)] : [saved],
      );
      void client.invalidateQueries({ queryKey: ["gate-visits", societyId] });
      void client.invalidateQueries({ queryKey: ["gate-shift-visits", societyId] });
      router.replace({
        pathname: "/gate/visit/[id]",
        params: {
          id: saved.id,
          societyId,
          // Nobody there can answer in the app: the visit page dials straight away.
          ...(submit.canAskInApp ? {} : { callFlatId: submit.chosenFlats[0]!.id }),
        },
      });
    } catch (e) {
      setError(e);
    }
  }

  const flatSummaryName =
    submit.chosenFlats.length === 1
      ? submit.chosenFlats[0]!.label
      : t("gate.nFlats", { count: submit.chosenFlats.length });

  const footerLabel =
    submit.reason === "offline"
      ? t("gate.offline")
      : submit.reason === "kind"
        ? t("gate.chooseType")
        : submit.reason === "flat"
          ? t("gate.chooseFlat")
          : submit.reason === "photo"
            ? t("gate.photoNeeded")
            : submit.reason === "photo_uploading"
              ? t("gate.photoSending")
              : submit.reason === "photo_failed"
                ? t("gate.photoFailed")
                : submit.reason === "phone"
                  ? t("gate.checkPhone")
                  : submit.canAskInApp
                    ? t("gate.askFlat", { flat: flatSummaryName })
                    : t("gate.saveAndCallFlat", { flat: flatSummaryName });

  const knownSummary = [known.data?.visitor_name, known.data?.company, known.data?.vehicle_number]
    .filter(Boolean)
    .join(", ");
  const showKnownSuggestion =
    Boolean(normalizedPhone) &&
    normalizedPhone !== dismissedKnownPhone &&
    Boolean(knownSummary);

  const companyOptions =
    kind === "delivery"
      ? [
          ...DELIVERY_COMPANIES.map((c) => ({ value: c, label: c })),
          { value: OTHER_COMPANY, label: t("gate.otherCompany") },
        ]
      : kind === "cab"
        ? [
            ...CAB_COMPANIES.map((c) => ({ value: c, label: c })),
            { value: OTHER_COMPANY, label: t("gate.otherCompany") },
          ]
        : [];

  return (
    <Screen
      top={
        <>
          <Header title={t("gate.newEntry")} onBack={confirmLeave} />
          <GateBanner online={online} />
        </>
      }
      footer={
        // The camera button is already on the page: a second, dead one here only confuses.
        submit.reason === "photo" && openStep === "photo" ? null : (
          <View style={styles.footer}>
            <ErrorText error={error} />
            <Button big label={footerLabel} disabled={!submit.ready} onPress={save} />
          </View>
        )
      }
    >
      {/* 1. Type */}
      {openStep === "type" || !kind ? (
        <Card>
          <Label>{t("gate.typeStep")}</Label>
          <View style={styles.typeGrid}>
            {ENTRY_KINDS.map((k) => (
              <View key={k} style={styles.typeCell}>
                <Button
                  big
                  kind={kind === k ? "primary" : "secondary"}
                  label={t(`kind.${k}`)}
                  onPress={() => chooseKind(k)}
                />
              </View>
            ))}
          </View>
        </Card>
      ) : (
        <CollapsedStep
          label={t("gate.typeStep")}
          value={t(`kind.${kind}`)}
          onChange={() => setOpenStep("type")}
        />
      )}

      {/* 2. Flat */}
      {kind ? (
        openStep === "flat" ? (
          <Card>
            <Label>{t("gate.flatStep")}</Label>
            {submit.chosenFlats.length > 0 ? (
              <View style={styles.chosenList}>
                {submit.chosenFlats.map((flat) => (
                  <View key={flat.id} style={[styles.chosenBox, { backgroundColor: p.soft }]}>
                    <View style={styles.chosenInfo}>
                      <Text style={[styles.flatLarge, { color: p.onSoft }]}>{flat.label}</Text>
                      <Body style={{ color: p.onSoft }}>
                        {flat.resident_names.join(", ") || t("gate.noResidentsListed")}
                      </Body>
                    </View>
                    <IconButton
                      icon="close"
                      label={`${t("common.remove")} ${flat.label}`}
                      onPress={() => removeFlat(flat.id)}
                    />
                  </View>
                ))}
                <Button
                  big
                  kind="secondary"
                  label={t("common.done")}
                  onPress={() => setOpenStep(photo.state.uri ? "details" : "photo")}
                />
              </View>
            ) : null}

            {blockList.length > 0 ? (
              <Choices
                options={[
                  { value: "", label: t("gate.allBlocks") },
                  ...blockList.map((b) => ({ value: b.name, label: b.name })),
                ]}
                value={selectedBlock ?? ""}
                onChange={(val) => setSelectedBlock(val || null)}
              />
            ) : null}

            <Field
              label={t("gate.searchFlat")}
              value={flatSearch}
              onChangeText={setFlatSearch}
              keyboardType="number-pad"
              autoCorrect={false}
            />

            {filteredFlats.length === 0 ? (
              <Muted>{t("gate.noFlatsFound")}</Muted>
            ) : (
              filteredFlats.map((flat) => {
                const picked = flatIds.includes(flat.id);
                return (
                  <Pressable
                    key={flat.id}
                    accessibilityRole="button"
                    accessibilityState={{ selected: picked }}
                    onPress={() => pickFlat(flat)}
                    style={({ pressed }) => [
                      styles.flatRow,
                      {
                        backgroundColor: picked ? p.soft : p.raised,
                        borderColor: picked ? p.accent : p.line,
                        opacity: pressed ? 0.8 : 1,
                      },
                    ]}
                  >
                    <Text style={[styles.flatLarge, { color: picked ? p.onSoft : p.text }]}>
                      {flat.label}
                    </Text>
                    <Body style={{ color: picked ? p.onSoft : p.muted }}>
                      {flat.resident_names.join(", ") || t("gate.noResidentsListed")}
                    </Body>
                  </Pressable>
                );
              })
            )}
          </Card>
        ) : submit.chosenFlats.length > 0 ? (
          <Card>
            <View style={styles.collapsedRow}>
              <View style={styles.collapsedText}>
                <Muted>{t("gate.flatStep")}</Muted>
                {submit.chosenFlats.map((flat) => (
                  <View key={flat.id}>
                    <Text style={[styles.flatLarge, { color: p.text }]}>{flat.label}</Text>
                    <Text style={[styles.residentLarge, { color: p.text }]}>
                      {flat.resident_names.join(", ") || t("gate.noResidentsListed")}
                    </Text>
                  </View>
                ))}
              </View>
              <Button kind="secondary" label={t("gate.change")} onPress={() => setOpenStep("flat")} />
            </View>
            {kind === "delivery" ? (
              <Button
                big
                kind="secondary"
                label={t("gate.addAnotherFlat")}
                onPress={() => setOpenStep("flat")}
              />
            ) : null}
          </Card>
        ) : null
      ) : null}

      {/* 3. Photo */}
      {flatIds.length > 0 ? (
        openStep === "photo" && !photo.state.uri ? (
          <Card>
            <Label>{t("gate.photoStep")}</Label>
            <VisitorCamera
              autoOpen
              online={online}
              onCaptured={async (raw) => {
                setOpenStep("details");
                await photo.capture(raw);
              }}
            />
          </Card>
        ) : photo.state.uri ? (
          <Card>
            <Label>{t("gate.photoStep")}</Label>
            <VisitorPhotoStatus
              state={photo.state}
              online={online}
              onRetry={photo.retry}
              onRetake={() => {
                photo.reset();
                setOpenStep("photo");
              }}
            />
          </Card>
        ) : null
      ) : null}

      {/* 4. Details */}
      {flatIds.length > 0 && photo.state.uri ? (
        <Card>
          <Label>{t("gate.detailsStep")}</Label>
          <Field
            label={t("gate.phone")}
            value={phone}
            onChangeText={(val) => {
              setPhone(val);
              setDismissedKnownPhone(null);
            }}
            keyboardType="phone-pad"
            maxLength={15}
          />
          {showKnownSuggestion && known.data ? (
            <Card tone="soft">
              <Strong>{t("gate.knownBefore", { who: knownSummary })}</Strong>
              <Row>
                <Button
                  label={t("gate.useThis")}
                  onPress={() => applyKnownVisitor(known.data!)}
                />
                <Button
                  kind="secondary"
                  label={t("common.no")}
                  onPress={() => setDismissedKnownPhone(normalizedPhone)}
                />
              </Row>
            </Card>
          ) : null}
          <Field label={t("gate.name")} value={name} onChangeText={setName} maxLength={120} />

          {kind === "delivery" || kind === "cab" ? (
            <>
              <Label>{t("gate.company")}</Label>
              <Choices
                big
                options={companyOptions}
                value={companyChoice}
                onChange={setCompanyChoice}
              />
              {companyChoice === OTHER_COMPANY ? (
                <Field
                  label={t("gate.companyName")}
                  value={customCompany}
                  onChangeText={setCustomCompany}
                  maxLength={120}
                />
              ) : null}
            </>
          ) : kind === "service" ? (
            <Field
              label={t("gate.company")}
              value={customCompany}
              onChangeText={setCustomCompany}
              maxLength={120}
            />
          ) : null}

          <Field
            label={t("gate.vehicle")}
            value={vehicle}
            onChangeText={setVehicle}
            autoCapitalize="characters"
            maxLength={20}
          />

          {kind === "guest" ? (
            <View style={styles.stepperBlock}>
              <Label>{t("gate.party")}</Label>
              <View style={styles.stepper}>
                <Button
                  big
                  kind="secondary"
                  label="-"
                  disabled={party <= 1}
                  onPress={() => setParty((n) => Math.max(1, n - 1))}
                />
                <Text
                  accessibilityLabel={t("visit.people", { count: party })}
                  style={[styles.partyValue, { color: p.text }]}
                >
                  {party}
                </Text>
                <Button
                  big
                  kind="secondary"
                  label="+"
                  disabled={party >= 50}
                  onPress={() => setParty((n) => Math.min(50, n + 1))}
                />
              </View>
            </View>
          ) : null}
        </Card>
      ) : null}
    </Screen>
  );
}

const styles = StyleSheet.create({
  footer: { gap: 8 },
  typeGrid: { flexDirection: "row", flexWrap: "wrap", gap: 8 },
  typeCell: { flexBasis: "47%", flexGrow: 1 },
  collapsedRow: { flexDirection: "row", alignItems: "center", gap: 12 },
  collapsedText: { flex: 1, gap: 4 },
  chosenList: { gap: 8 },
  chosenBox: {
    flexDirection: "row",
    alignItems: "center",
    borderRadius: radius.small,
    paddingHorizontal: 12,
    paddingVertical: 10,
    gap: 8,
  },
  chosenInfo: { flex: 1, gap: 2 },
  flatRow: {
    minHeight: 58,
    borderRadius: radius.small,
    borderWidth: 1,
    paddingHorizontal: 14,
    paddingVertical: 10,
    gap: 2,
  },
  flatLarge: { fontFamily: type.heading, fontSize: 22, lineHeight: 28 },
  residentLarge: { fontFamily: type.bold, fontSize: 18, lineHeight: 26 },
  stepperBlock: { gap: 6 },
  stepper: { flexDirection: "row", alignItems: "center", gap: 16 },
  partyValue: { fontFamily: type.heading, fontSize: 26, lineHeight: 34, minWidth: 40, textAlign: "center" },
});
