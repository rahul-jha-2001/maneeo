import { useQueryClient } from "@tanstack/react-query";
import { router, useLocalSearchParams } from "expo-router";
import { useEffect, useMemo, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert, Linking, StyleSheet, Text, View } from "react-native";

import { getClockOffset } from "../../../api/client";
import type { CallNumber, GateFlat, VisitFlat, VisitOut } from "../../../api/types";
import { GateBanner } from "../../../features/GateBits";
import { Header } from "../../../features/TopBar";
import { formatCountdown, formatDurationParts, minutesInside, secondsLeft } from "../../../gate/countdown";
import {
  gateCall,
  useGateDesk,
  useGateOnline,
  useGateVisits,
  useShiftVisits,
} from "../../../gate/queries";
import { canAskVisitAgain, canCallFlat, effectiveStatus } from "../../../gate/visitState";
import { useProfiles } from "../../../session";
import {
  Body,
  Button,
  Card,
  Chip,
  ErrorText,
  Muted,
  Photo,
  Row,
  Screen,
  Strong,
  Title,
} from "../../../ui";
import { type, usePalette } from "../../../ui/theme";
import { useNow } from "../../../ui/useNow";

type ActiveCall = { flatId: string; label: string; name: string; phone: string };

function FlatLine({
  flat,
  gateFlat,
  canCall,
  online,
  activeCall,
  onCall,
}: {
  flat: VisitFlat;
  gateFlat: GateFlat | undefined;
  canCall: boolean;
  online: boolean;
  activeCall: ActiveCall | null;
  onCall: () => void;
}) {
  const { t } = useTranslation();
  const p = usePalette();
  const isCallingThis = activeCall?.flatId === flat.flat_id;
  const open = flat.decision === "pending" || flat.decision === "no_response";
  const decisionTone =
    flat.decision === "approved"
      ? "soft"
      : flat.decision === "refused"
        ? "danger"
        : flat.decision === "no_response"
          ? "warn"
          : undefined;

  return (
    <Card>
      <View style={styles.flatHead}>
        <View style={styles.flatMeta}>
          <Text style={[styles.flatLarge, { color: p.text }]}>{flat.label}</Text>
          {gateFlat?.resident_names.length ? (
            <Body>{gateFlat.resident_names.join(", ")}</Body>
          ) : null}
        </View>
        <Chip label={t(`decision.${flat.decision}`)} tone={decisionTone} />
      </View>
      {flat.decided_by ? (
        <Muted>
          {t("visit.answeredBy", { what: t(`decision.${flat.decision}`), who: flat.decided_by })}
        </Muted>
      ) : null}
      {open && gateFlat?.can_ask_in_app === false ? <Muted>{t("gate.appCannotAsk")}</Muted> : null}

      {open && canCall ? (
        <Button
          big
          kind="secondary"
          disabled={!online}
          label={isCallingThis ? t("gate.dial", { name: activeCall.name }) : t("gate.call")}
          onPress={onCall}
        />
      ) : null}
    </Card>
  );
}

export default function GateVisit() {
  const { t } = useTranslation();
  const p = usePalette();
  const client = useQueryClient();
  const params = useLocalSearchParams<{ id: string; societyId?: string; callFlatId?: string }>();
  const { profile } = useProfiles();
  const societyId = params.societyId ?? profile?.societyId ?? "";
  const online = useGateOnline();
  const desk = useGateDesk(societyId);
  const shiftId = desk.data?.shift?.id;
  const visits = useGateVisits(societyId, true);
  const shiftVisits = useShiftVisits(societyId, shiftId);
  const now = useNow(1000);

  const [activeCall, setActiveCall] = useState<ActiveCall | null>(null);
  const [error, setError] = useState<unknown>(null);
  const autoCalled = useRef(false);

  const visit =
    visits.data?.find((v) => v.id === params.id) ??
    shiftVisits.data?.find((v) => v.id === params.id) ??
    null;

  const offsetMs = getClockOffset();
  const serverNow = now + offsetMs;

  const flatsById = useMemo(
    () => new Map((desk.data?.flats ?? []).map((f) => [f.id, f])),
    [desk.data?.flats],
  );

  function updateCache(updated: VisitOut) {
    client.setQueryData<VisitOut[]>(["gate-visits", societyId], (old) =>
      old ? old.map((v) => (v.id === updated.id ? updated : v)) : [updated],
    );
    void client.invalidateQueries({ queryKey: ["gate-visits", societyId] });
    void client.invalidateQueries({ queryKey: ["gate-shift-visits", societyId] });
  }

  async function callFlat(flat: VisitFlat) {
    if (!visit) return;
    setError(null);
    try {
      const found = await gateCall<CallNumber>(
        `/api/societies/${societyId}/gate/visits/${visit.id}/call-number`,
        { method: "POST", body: { flat_id: flat.flat_id } },
      );
      setActiveCall({
        flatId: flat.flat_id,
        label: flat.label,
        name: found.name,
        phone: found.phone,
      });
      // A phone with no SIM cannot dial; the number stays on screen.
      await Linking.openURL(`tel:${found.phone}`).catch(() => undefined);
    } catch (e) {
      setError(e);
    }
  }

  useEffect(() => {
    if (autoCalled.current || !params.callFlatId || !visit || !online) return;
    const flat = visit.flats.find((f) => f.flat_id === params.callFlatId);
    if (!flat || !canCallFlat(visit, flat, flatsById.get(flat.flat_id), serverNow)) return;
    autoCalled.current = true;
    gateCall<CallNumber>(
      `/api/societies/${societyId}/gate/visits/${visit.id}/call-number`,
      { method: "POST", body: { flat_id: flat.flat_id } },
    ).then(
      (found) => {
        setActiveCall({
          flatId: flat.flat_id,
          label: flat.label,
          name: found.name,
          phone: found.phone,
        });
        void Linking.openURL(`tel:${found.phone}`).catch(() => undefined);
      },
      (e) => setError(e),
    );
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [params.callFlatId, visit?.id]);

  async function phoneAnswer(flatId: string, decision: "approved" | "refused") {
    if (!visit) return;
    setError(null);
    try {
      const updated = await gateCall<VisitOut>(
        `/api/societies/${societyId}/gate/visits/${visit.id}/phone-answer`,
        { method: "POST", body: { flat_id: flatId, decision } },
      );
      setActiveCall(null);
      updateCache(updated);
    } catch (e) {
      setError(e);
    }
  }

  async function runAction(action: "enter" | "ask-again" | "leave" | "turn-away") {
    if (!visit) return;
    setError(null);
    try {
      const updated = await gateCall<VisitOut>(
        `/api/societies/${societyId}/gate/visits/${visit.id}/${action}`,
        { method: "POST" },
      );
      updateCache(updated);
      if (action === "enter" || action === "leave" || action === "turn-away") router.back();
    } catch (e) {
      setError(e);
    }
  }

  function confirmTurnAway() {
    Alert.alert(t("gate.turnAway"), t("gate.turnAwayConfirm"), [
      { text: t("common.no"), style: "cancel" },
      { text: t("gate.turnAway"), style: "destructive", onPress: () => void runAction("turn-away") },
    ]);
  }

  const headerTitle = visit
    ? (visit.visitor_name ?? visit.company ?? t(`kind.${visit.kind}`))
    : t("home.gate");

  const status = visit ? effectiveStatus(visit, serverNow) : null;
  const left = visit ? secondsLeft(visit.expires_at, offsetMs, now) : 0;

  let statusHeading = "";
  let statusTone: "soft" | "warn" | "danger" | undefined;
  if (visit && status) {
    if (status === "approved") {
      statusHeading = t("visitStatus.approved");
      statusTone = "soft";
    } else if (status === "waiting") {
      statusHeading = `${t("visitStatus.waiting")} · ${t("visit.timeLeft", { time: formatCountdown(left) })}`;
    } else if (status === "expired") {
      statusHeading = t("gate.noAnswer");
      statusTone = "warn";
    } else if (status === "refused") {
      statusHeading = t("gate.saidNo");
      statusTone = "danger";
    } else if (status === "inside") {
      const mins = minutesInside(visit.entered_at, visit.arrived_at, offsetMs, now);
      const { hours, minutes } = formatDurationParts(mins);
      const dur =
        hours === 0
          ? t("gate.inMinutes", { minutes })
          : minutes === 0
            ? t("gate.inHours", { hours })
            : t("gate.inHoursMinutes", { hours, minutes });
      statusHeading = `${t("visitStatus.inside")} · ${dur}`;
      statusTone = "soft";
    } else if (status === "turned_away") {
      statusHeading = t("visitStatus.turned_away");
    } else {
      statusHeading = t("gate.left");
    }
  }

  const details = visit
    ? [
        t(`kind.${visit.kind}`),
        visit.company,
        visit.vehicle_number,
        visit.party_size > 1 ? t("visit.people", { count: visit.party_size }) : null,
      ]
        .filter(Boolean)
        .join(" · ")
    : "";

  const next =
    status === "approved"
      ? ({ action: "enter", label: t("gate.letIn") } as const)
      : visit && canAskVisitAgain(visit, flatsById, serverNow)
        ? ({ action: "ask-again", label: t("gate.askAgain") } as const)
        : status === "inside"
          ? ({ action: "leave", label: t("gate.left") } as const)
          : null;
  // A flat that answers in the app during the call no longer needs the guard to say what it said.
  const calledFlat = visit?.flats.find((f) => f.flat_id === activeCall?.flatId);
  const asking =
    visit && calledFlat && canCallFlat(visit, calledFlat, flatsById.get(calledFlat.flat_id), serverNow)
      ? activeCall
      : null;
  const canTurnAway = status === "waiting" || status === "approved" || status === "expired";

  return (
    <Screen
      top={
        <>
          <Header title={headerTitle} />
          <GateBanner online={online} />
        </>
      }
      footer={
        // Pinned: the photo is tall, and the next step must not be below the screen.
        asking || next || error ? (
          <>
            <ErrorText error={error} />
            {asking ? (
              <>
                <Strong>{t("gate.whatDidFlatSay", { flat: asking.label })}</Strong>
                <Title selectable style={styles.phoneNumber}>
                  {asking.phone}
                </Title>
                <Row>
                  <Button
                    big
                    grow
                    disabled={!online}
                    label={t("gate.allowed")}
                    onPress={() => void phoneAnswer(asking.flatId, "approved")}
                  />
                  <Button
                    big
                    grow
                    kind="secondary"
                    disabled={!online}
                    label={t("gate.saidNo")}
                    onPress={() => void phoneAnswer(asking.flatId, "refused")}
                  />
                </Row>
              </>
            ) : next ? (
              <Button
                big
                disabled={!online}
                label={next.label}
                onPress={() => void runAction(next.action)}
              />
            ) : null}
          </>
        ) : null
      }
    >
      {!visit ? (
        <Body>{visits.isPending ? t("gate.loading") : t("gate.visitMissing")}</Body>
      ) : (
        <>
          {visit.photo ? (
            <Photo uri={visit.photo.url} label={t("photo.visitor")} size="full" />
          ) : null}

          <Card tone={statusTone}>
            <Text
              style={[
                styles.statusBig,
                {
                  color:
                    statusTone === "soft"
                      ? p.onSoft
                      : statusTone === "warn"
                        ? p.onWarn
                        : statusTone === "danger"
                          ? p.onDangerSoft
                          : p.text,
                },
              ]}
            >
              {statusHeading}
            </Text>
            {details ? <Body>{details}</Body> : null}
          </Card>

          {visit.flats.map((flat) => (
            <FlatLine
              key={flat.flat_id}
              flat={flat}
              gateFlat={flatsById.get(flat.flat_id)}
              canCall={canCallFlat(visit, flat, flatsById.get(flat.flat_id), serverNow)}
              online={online}
              activeCall={activeCall}
              onCall={() => void callFlat(flat)}
            />
          ))}

          {canTurnAway ? (
            <View style={styles.bottomDestructive}>
              <Button
                big
                kind="destructive"
                disabled={!online}
                label={t("gate.turnAway")}
                onPress={confirmTurnAway}
              />
            </View>
          ) : null}
        </>
      )}
    </Screen>
  );
}

const styles = StyleSheet.create({
  statusBig: { fontFamily: type.heading, fontSize: 22, lineHeight: 30 },
  flatHead: { flexDirection: "row", alignItems: "flex-start", justifyContent: "space-between", gap: 8 },
  flatMeta: { flex: 1, gap: 2 },
  flatLarge: { fontFamily: type.heading, fontSize: 22, lineHeight: 28 },
  phoneNumber: { fontSize: 26, lineHeight: 34 },
  bottomDestructive: { marginTop: 12 },
});
