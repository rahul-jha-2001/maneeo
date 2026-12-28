import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { View } from "react-native";

import type { VisitKind } from "../../api/types";
import { GateBanner, useGateName } from "../../features/GateBits";
import { useGateTheme, type GateTheme } from "../../features/gateTheme";
import { useGate } from "../../gate/context";
import { formatCountdown, secondsLeft } from "../../gate/countdown";
import { gateLists, type LocalVisit } from "../../gate/visitState";
import { Body, Button, Card, Choices, ErrorText, Field, Muted, Row, Screen, Strong, Title } from "../../ui";
import { useNow } from "../../ui/useNow";
import { LanguageChoice } from "../login";

const KINDS: VisitKind[] = ["guest", "delivery", "cab", "service"];

function StartShift() {
  const { t } = useTranslation();
  const { engine, state } = useGate();
  const gateName = useGateName();
  const [guard, setGuard] = useState<string | null>(null);
  const [pin, setPin] = useState("");
  const [error, setError] = useState<unknown>(null);

  async function start() {
    const chosen = state.data?.guards.find((g) => g.role_id === guard);
    if (!chosen) return;
    setError(null);
    try {
      await engine.startShift(chosen.role_id, chosen.name, pin);
    } catch (e) {
      setError(e);
    }
    setPin("");
  }

  return (
    <Screen top={<GateBanner />}>
      <Title>{gateName}</Title>
      <LanguageChoice />
      <Strong>{t("gate.whoAreYou")}</Strong>
      <Choices
        big
        options={(state.data?.guards ?? []).map((g) => ({ value: g.role_id, label: g.name }))}
        value={guard}
        onChange={setGuard}
      />
      {guard ? (
        <>
          <Field label={t("gate.pin")} value={pin} onChangeText={setPin} keyboardType="number-pad" secureTextEntry maxLength={6} />
          <Button big label={t("gate.startShift")} onPress={start} disabled={pin.length !== 6} />
        </>
      ) : null}
      <ErrorText error={error} />
    </Screen>
  );
}

function VisitRow({ visit, action }: { visit: LocalVisit; action?: React.ReactNode }) {
  const { t } = useTranslation();
  const who = visit.visitorName ?? visit.company ?? t(`kind.${visit.kind}`);
  return (
    <Card onPress={() => router.push({ pathname: "/gate/visit/[id]", params: { id: visit.id } })}>
      <Row>
        <View style={{ flex: 1 }}>
          <Strong>{visit.flats.map((f) => f.label).join(", ")}</Strong>
          <Body>{who}</Body>
          {visit.vehicle ? <Muted>{visit.vehicle}</Muted> : null}
        </View>
        {action}
      </Row>
    </Card>
  );
}

function Home() {
  const { t } = useTranslation();
  const { engine, state } = useGate();
  const gateName = useGateName();
  const now = useNow();
  const lists = gateLists(state.visits, now);
  const responseSeconds = state.data?.visitor_response_seconds ?? 60;
  const [error, setError] = useState<unknown>(null);
  const theme = useGateTheme();

  const step = (visitId: string, kind: "entered" | "left") => async () => {
    setError(null);
    try {
      await engine.record([{ visit_id: visitId, kind }]);
    } catch (e) {
      setError(e);
    }
  };

  return (
    <Screen
      top={
        <>
          <Row>
            <Title style={{ flex: 1 }}>{gateName}</Title>
            <Strong>{state.shift?.guardName}</Strong>
          </Row>
          <GateBanner />
          {state.shift && !state.shift.pinVerified ? <Muted>{t("gate.pinNotChecked")}</Muted> : null}
        </>
      }
    >
      <Row>
        {KINDS.map((kind) => (
          <View key={kind} style={{ flexBasis: "45%", flexGrow: 1 }}>
            <Button big label={t(`kind.${kind}`)} onPress={() => router.push({ pathname: "/gate/entry", params: { kind } })} />
          </View>
        ))}
      </Row>
      <Button big kind="secondary" label={t("gate.code")} onPress={() => router.push("/gate/code")} />
      <Button kind="secondary" label={t("gate.shiftEntries")} onPress={() => router.push("/gate/shift")} />
      <ErrorText error={error} />

      {lists.waiting.length ? <Title>{t("gate.waiting", { count: lists.waiting.length })}</Title> : null}
      {lists.waiting.map((visit) => {
        const left = secondsLeft(visit, responseSeconds, state.offsetMs, now);
        return (
          <VisitRow
            key={visit.id}
            visit={visit}
            action={<Title>{left && state.online ? formatCountdown(left) : t("gate.call")}</Title>}
          />
        );
      })}

      {lists.approved.length ? <Title>{t("gate.ready", { count: lists.approved.length })}</Title> : null}
      {lists.approved.map((visit) => (
        <VisitRow key={visit.id} visit={visit} action={<Button big label={t("gate.entered")} onPress={step(visit.id, "entered")} />} />
      ))}

      {lists.refused.length ? <Title>{t("gate.refused", { count: lists.refused.length })}</Title> : null}
      {lists.refused.map((visit) => (
        <VisitRow key={visit.id} visit={visit} />
      ))}

      <Title>{t("gate.inside", { count: lists.inside.length })}</Title>
      {lists.inside.map((visit) => (
        <VisitRow key={visit.id} visit={visit} action={<Button big kind="secondary" label={t("gate.left")} onPress={step(visit.id, "left")} />} />
      ))}

      <Choices<GateTheme>
        options={(["auto", "day", "night"] as const).map((value) => ({ value, label: t(`gate.theme.${value}`) }))}
        value={theme.choice}
        onChange={theme.choose}
      />
    </Screen>
  );
}

export default function GateHome() {
  const { t } = useTranslation();
  const { state } = useGate();
  if (!state.data)
    return (
      <Screen>
        <GateBanner />
        <Body>{t("gate.loading")}</Body>
      </Screen>
    );
  return state.shift ? <Home /> : <StartShift />;
}
