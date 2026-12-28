import { randomUUID } from "expo-crypto";
import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import { ApiError } from "../../api/client";
import type { CodeMatch } from "../../gate/codes";
import { GateBanner } from "../../features/GateBits";
import { VisitorPhoto } from "../../features/VisitorCamera";
import { useGate } from "../../gate/context";
import { Body, Button, Card, ErrorText, Field, Photo, Row, Screen, Strong, Title } from "../../ui";

export default function Code() {
  const { t } = useTranslation();
  const { engine, state } = useGate();
  const [code, setCode] = useState("");
  const [match, setMatch] = useState<CodeMatch | null>(null);
  const [photo, setPhoto] = useState<string | null>(null);
  const [error, setError] = useState<unknown>(null);
  // One per code: pressing again after a lost answer cannot save the same guest twice.
  const [visitId, setVisitId] = useState(randomUUID);

  const labels = (ids: string[]) =>
    state.data?.flats.filter((f) => ids.includes(f.id)).map((f) => f.label).join(", ") ?? "";

  async function check() {
    setError(null);
    try {
      const found = await engine.findCode(code);
      setMatch(found);
      if (!found) setError(new ApiError(0, "invalid_code", ""));
    } catch (e) {
      setError(e);
    }
  }

  async function letIn() {
    if (!match) return;
    setError(null);
    const visit =
      match.type === "pass"
        ? {
            kind: "guest" as const,
            flat_ids: [match.pass.flat_id],
            visitor_name: match.pass.visitor_name,
            pass_id: match.pass.id,
          }
        : {
            kind: "daily_help" as const,
            flat_ids: match.help.flat_ids,
            visitor_name: match.help.name,
            gate_code_id: match.help.id,
          };
    try {
      await engine.record(
        [
          { visit_id: visitId, kind: "arrived", visit: { ...visit, party_size: 1 } },
          { visit_id: visitId, kind: "entered" },
        ],
        photo ?? undefined,
      );
      router.back();
    } catch (e) {
      setError(e);
    }
  }

  // Only 6-digit guest passes for now. The daily help parts wait until that section is back.
  // Daily help who work for no flat cannot be recorded: an entry needs a flat.
  const usable = match && (match.type === "pass" || match.help.flat_ids.length > 0);
  // Daily help are known by the photo the office saved. A guest with a pass is photographed.
  const needsPhoto = match?.type === "pass" && !photo;

  return (
    <Screen>
      {state.online ? null : <GateBanner />}
      <Row>
        <Button kind="secondary" label={t("common.back")} onPress={() => router.back()} />
        <Title>{t("gate.code")}</Title>
      </Row>
      <Field
        label={t("gate.enterCode")}
        value={code}
        onChangeText={(value) => {
          setCode(value.replace(/\D/g, ""));
          setMatch(null);
          setVisitId(randomUUID());
          setPhoto(null);
          setError(null);
        }}
        keyboardType="number-pad"
        maxLength={6}
      />
      <Button big label={t("gate.check")} onPress={check} disabled={!state.online || code.length !== 6} />
      {match ? (
        <Card tone="soft">
          {match.type === "help" && match.help.photo ? <Photo uri={match.help.photo.url} label={t("photo.of", { name: match.help.name })} size={120} /> : null}
          <Title>
            {match.type === "pass" ? (match.pass.visitor_name ?? t("kind.guest")) : match.help.name}
          </Title>
          {match.type === "help" ? <Body>{match.help.relations.map((r) => t(`relation.${r}`)).join(", ")}</Body> : null}
          <Strong>{labels(match.type === "pass" ? [match.pass.flat_id] : match.help.flat_ids)}</Strong>
          {usable ? null : <Body>{t("gate.noFlats")}</Body>}
          {match.type === "pass" ? <VisitorPhoto photo={photo} onChange={setPhoto} /> : null}
          {needsPhoto ? <Body>{t("gate.photoNeeded")}</Body> : null}
          <Button big label={t("gate.letIn")} onPress={letIn} disabled={!state.online || !usable || needsPhoto} />
        </Card>
      ) : null}
      <ErrorText error={error} />
    </Screen>
  );
}
