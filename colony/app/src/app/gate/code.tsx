import { useQuery, useQueryClient } from "@tanstack/react-query";
import { randomUUID } from "expo-crypto";
import { router, useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { ActivityIndicator, StyleSheet, Text, View } from "react-native";

import type { GateCodeOut, VisitOut } from "../../api/types";
import { GateBanner } from "../../features/GateBits";
import { Header } from "../../features/TopBar";
import { useVisitorPhoto, VisitorCamera, VisitorPhotoStatus } from "../../features/VisitorCamera";
import { gateCall, useGateDesk, useGateOnline } from "../../gate/queries";
import { useProfiles } from "../../session";
import { Body, Button, Card, ErrorText, Field, Label, Screen, Strong } from "../../ui";
import { type, usePalette } from "../../ui/theme";

export default function Code() {
  const { t } = useTranslation();
  const p = usePalette();
  const client = useQueryClient();
  const params = useLocalSearchParams<{ societyId?: string }>();
  const { profile } = useProfiles();
  const societyId = params.societyId ?? profile?.societyId ?? "";
  const online = useGateOnline();
  const desk = useGateDesk(societyId);
  const photo = useVisitorPhoto(societyId);

  const [code, setCode] = useState("");
  const [visitId, setVisitId] = useState(randomUUID);
  const [createdVisit, setCreatedVisit] = useState<VisitOut | null>(null);
  const [submitError, setSubmitError] = useState<unknown>(null);

  const lookup = useQuery({
    queryKey: ["gate-code", societyId, code],
    queryFn: () =>
      gateCall<GateCodeOut>(`/api/societies/${societyId}/gate/codes`, {
        method: "POST",
        body: { code },
      }),
    enabled: Boolean(code.length === 6 && online && societyId),
    retry: false,
    gcTime: 0,
    staleTime: 0,
  });

  const pass = code.length === 6 ? (lookup.data?.pass ?? null) : null;

  function onCodeChange(raw: string) {
    const digits = raw.replace(/\D/g, "").slice(0, 6);
    setCode(digits);
    if (digits !== code) {
      setCreatedVisit(null);
      setVisitId(randomUUID());
      photo.reset();
      setSubmitError(null);
    }
  }

  async function letIn() {
    if (!pass || !photo.state.photoId) return;
    setSubmitError(null);
    let visit = createdVisit;
    if (!visit) {
      try {
        visit = await gateCall<VisitOut>(`/api/societies/${societyId}/gate/visits`, {
          method: "POST",
          body: {
            id: visitId,
            kind: "guest",
            flat_ids: [pass.flat_id],
            visitor_name: pass.visitor_name,
            party_size: 1,
            pass_id: pass.id,
            photo_id: photo.state.photoId,
          },
        });
        setCreatedVisit(visit);
        client.setQueryData<VisitOut[]>(["gate-visits", societyId], (old) =>
          old ? [visit!, ...old.filter((v) => v.id !== visit!.id)] : [visit!],
        );
      } catch (e) {
        setSubmitError(e);
        return;
      }
    }

    try {
      const entered = await gateCall<VisitOut>(
        `/api/societies/${societyId}/gate/visits/${visit.id}/enter`,
        { method: "POST" },
      );
      client.setQueryData<VisitOut[]>(["gate-visits", societyId], (old) =>
        old ? [entered, ...old.filter((v) => v.id !== entered.id)] : [entered],
      );
      void client.invalidateQueries({ queryKey: ["gate-visits", societyId] });
      void client.invalidateQueries({ queryKey: ["gate-shift-visits", societyId] });
      router.back();
    } catch {
      // Never create a second visit if entering fails; continue on the visit page.
      void client.invalidateQueries({ queryKey: ["gate-visits", societyId] });
      void client.invalidateQueries({ queryKey: ["gate-shift-visits", societyId] });
      router.replace({
        pathname: "/gate/visit/[id]",
        params: { id: visit.id, societyId },
      });
    }
  }

  const gateFlat = pass ? desk.data?.flats.find((f) => f.id === pass.flat_id) : undefined;
  const readyToEnter = Boolean(
    pass && online && photo.state.status === "uploaded" && photo.state.photoId,
  );

  return (
    <Screen
      top={
        <>
          <Header title={t("gate.code")} />
          <GateBanner online={online} />
        </>
      }
    >
      <Field
        label={t("gate.enterCode")}
        value={code}
        onChangeText={onCodeChange}
        keyboardType="number-pad"
        maxLength={6}
        autoFocus
      />

      {lookup.isFetching ? (
        <View style={styles.loadingRow}>
          <ActivityIndicator size="small" color={p.accent} />
          <Body>{t("gate.checkingCode")}</Body>
        </View>
      ) : null}

      <ErrorText error={submitError ?? (code.length === 6 ? lookup.error : null)} />

      {pass ? (
        <Card tone="soft">
          <Text style={[styles.flatLarge, { color: p.onSoft }]}>{gateFlat?.label ?? ""}</Text>
          {gateFlat?.resident_names.length ? (
            <Body style={{ color: p.onSoft }}>{gateFlat.resident_names.join(", ")}</Body>
          ) : null}
          <Strong style={{ color: p.onSoft }}>{pass.visitor_name ?? t("kind.guest")}</Strong>
          <Body style={{ color: p.onSoft }}>
            {t("gate.entriesLeft", { count: pass.entries_left })}
          </Body>

          <Label>{t("gate.photoStep")}</Label>
          {!photo.state.uri ? (
            <VisitorCamera online={online} onCaptured={photo.capture} />
          ) : (
            <VisitorPhotoStatus
              state={photo.state}
              online={online}
              onRetry={photo.retry}
              onRetake={photo.reset}
            />
          )}

          <Button
            big
            label={photo.state.status === "uploading" ? t("gate.photoSending") : t("gate.letIn")}
            disabled={!readyToEnter}
            onPress={letIn}
          />
        </Card>
      ) : null}
    </Screen>
  );
}

const styles = StyleSheet.create({
  loadingRow: { flexDirection: "row", alignItems: "center", gap: 8 },
  flatLarge: { fontFamily: type.heading, fontSize: 24, lineHeight: 32 },
});
