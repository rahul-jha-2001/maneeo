import { router, useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Linking } from "react-native";

import type { CallNumber } from "../../../api/types";
import { GateBanner } from "../../../features/GateBits";
import { Header } from "../../../features/TopBar";
import { useGate } from "../../../gate/context";
import { formatCountdown, secondsLeft } from "../../../gate/countdown";
import type { LocalFlat, LocalVisit } from "../../../gate/visitState";
import { Body, Button, Card, Chip, ErrorText, Muted, Row, Screen, Strong, Title } from "../../../ui";
import { useNow } from "../../../ui/useNow";

function FlatAnswer({ visit, flat, left }: { visit: LocalVisit; flat: LocalFlat; left: number }) {
  const { t } = useTranslation();
  const { engine, state } = useGate();
  const [number, setNumber] = useState<CallNumber | null>(null);
  const [noNumber, setNoNumber] = useState(false);
  const [calling, setCalling] = useState(false);
  const [error, setError] = useState<unknown>(null);

  const open = flat.decision === "pending" || flat.decision === "no_response";
  const canAsk = state.data?.flats.find((f) => f.id === flat.flatId)?.can_ask_in_app ?? true;
  // Give the app its time first, unless the question cannot have reached anyone.
  const mayCall = !state.online || !canAsk || left === 0 || flat.decision === "no_response";

  async function call() {
    setCalling(true);
    setNoNumber(false);
    try {
      const found = await engine.callNumber(visit.id, flat.flatId);
      setNumber(found);
      // A phone with no SIM cannot dial; the number stays on screen for another one.
      await Linking.openURL(`tel:${found.phone}`).catch(() => undefined);
    } catch {
      setNoNumber(true);
    }
  }

  const answer = (kind: "approved" | "refused" | "no_response") => async () => {
    setError(null);
    try {
      await engine.record([
        {
          visit_id: visit.id,
          kind,
          flat_id: flat.flatId,
          ...(kind === "no_response" ? {} : { decided_via: "phone_call" as const }),
        },
      ]);
    } catch (e) {
      setError(e);
    }
  };

  return (
    <Card>
      <Row>
        <Title style={{ flex: 1 }}>{flat.label}</Title>
        <Chip
          label={t(`decision.${flat.decision}`)}
          tone={flat.decision === "approved" ? "soft" : flat.decision === "refused" ? "danger" : "warn"}
        />
      </Row>
      {flat.decidedBy ? <Muted>{flat.decidedBy}</Muted> : null}
      {open && !canAsk ? <Body>{t("gate.appCannotAsk")}</Body> : null}
      {open && !state.online ? <Body>{t("gate.offlineAsk")}</Body> : null}
      {open && mayCall ? (
        <>
          {number ? (
            <Title selectable style={{ fontSize: 34, textAlign: "center" }}>
              {number.phone}
            </Title>
          ) : null}
          <Button big label={number ? t("gate.dial", { name: number.name }) : t("gate.call")} onPress={call} />
          {noNumber ? <Body>{t("gate.cannotGetNumber")}</Body> : null}
          {calling || !state.online ? (
            <>
              <Strong>{t("gate.recordAnswer")}</Strong>
              <Button big label={t("gate.saidYes")} onPress={answer("approved")} />
              <Button big kind="danger" label={t("gate.saidNo")} onPress={answer("refused")} />
              {flat.decision === "pending" ? (
                <Button big kind="secondary" label={t("gate.noAnswer")} onPress={answer("no_response")} />
              ) : null}
            </>
          ) : null}
        </>
      ) : null}
      <ErrorText error={error} />
    </Card>
  );
}

export default function GateVisit() {
  const { t } = useTranslation();
  const { engine, state } = useGate();
  const { id } = useLocalSearchParams<{ id: string }>();
  const now = useNow();
  const visit = state.visits.find((v) => v.id === id);
  const [error, setError] = useState<unknown>(null);
  const left = visit
    ? secondsLeft(visit, state.data?.visitor_response_seconds ?? 60, state.offsetMs, now)
    : 0;

  const step = (kind: "entered" | "left") => async () => {
    setError(null);
    try {
      await engine.record([{ visit_id: id, kind }]);
      router.back();
    } catch (e) {
      setError(e);
    }
  };

  return (
    <Screen top={<Header title={visit ? (visit.visitorName ?? visit.company ?? t(`kind.${visit.kind}`)) : ""} />}>
      <GateBanner />
      {visit ? (
        <>
          <Row>
            <Chip label={t(`kind.${visit.kind}`)} />
            <Chip label={t(`visitStatus.${visit.status}`)} tone="soft" />
            {visit.status === "waiting" && state.online && left ? <Title>{formatCountdown(left)}</Title> : null}
          </Row>
          {visit.vehicle ? <Body>{visit.vehicle}</Body> : null}
          {visit.flats.map((flat) => (
            <FlatAnswer key={flat.flatId} visit={visit} flat={flat} left={left} />
          ))}
          {visit.status === "approved" ? <Button big label={t("gate.entered")} onPress={step("entered")} /> : null}
          {visit.status === "inside" ? <Button big label={t("gate.left")} onPress={step("left")} /> : null}
          <ErrorText error={error} />
        </>
      ) : (
        <Body>{t("common.empty")}</Body>
      )}
    </Screen>
  );
}
