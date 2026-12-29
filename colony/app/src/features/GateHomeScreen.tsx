import { useQueryClient } from "@tanstack/react-query";
import { randomUUID } from "expo-crypto";
import { router } from "expo-router";
import { useEffect, useMemo, useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert, BackHandler, Pressable, StyleSheet, Text, View } from "react-native";

import { getClockOffset } from "../api/client";
import type { GateDesk, GateFlat, ShiftOut, VisitOut } from "../api/types";
import { formatCountdown, formatDurationParts, minutesInside, secondsLeft } from "../gate/countdown";
import {
  gateCall,
  useGateAnswerFeedback,
  useGateDesk,
  useGateOnline,
  useGateVisits,
} from "../gate/queries";
import { canAskVisitAgain, canCallVisit, effectiveStatus, filterInside, gateLists } from "../gate/visitState";
import type { Profile } from "../home/profiles";
import { useProfiles } from "../session";
import {
  Body,
  Button,
  Card,
  Chip,
  Choices,
  ErrorText,
  Field,
  Icon,
  IconButton,
  Label,
  Muted,
  Photo,
  Row,
  Screen,
  Strong,
  Title,
} from "../ui";
import { radius, type, usePalette } from "../ui/theme";
import { useNow } from "../ui/useNow";
import { GateBanner } from "./GateBits";
import { useGateTheme, type GateTheme } from "./gateTheme";

type Props = {
  societyId: string;
  canGoBack?: boolean;
  profiles?: Profile[];
  currentProfile?: Profile | null;
  onSwitchProfile?: (key: string) => void;
};

function ProfileSwitcher({
  profiles,
  currentProfile,
  onSwitch,
}: {
  profiles: Profile[];
  currentProfile: Profile | null;
  onSwitch: (key: string) => void;
}) {
  const { t } = useTranslation();
  const place = (p: Profile) => (p.kind === "resident" ? p.flat.label : t(`home.${p.kind}`));
  return (
    <Choices
      options={profiles.map((p) => ({ value: p.key, label: `${p.societyName} · ${place(p)}` }))}
      value={currentProfile?.key ?? null}
      onChange={onSwitch}
    />
  );
}

function StartShift({
  societyId,
  desk,
  online,
  canGoBack,
  profiles,
  currentProfile,
  onSwitchProfile,
}: Props & { desk: GateDesk; online: boolean }) {
  const { t } = useTranslation();
  const { me } = useProfiles();
  const client = useQueryClient();
  const gates = desk.gates.filter((g) => g.is_active);
  const [selectedGateId, setSelectedGateId] = useState<string | null>(null);
  const [shiftId, setShiftId] = useState(randomUUID);
  const [switching, setSwitching] = useState(false);
  const [error, setError] = useState<unknown>(null);

  const gateId = gates.length === 1 ? gates[0]!.id : selectedGateId;

  async function start() {
    if (!gateId) return;
    setError(null);
    try {
      const shift = await gateCall<ShiftOut>(`/api/societies/${societyId}/gate/shifts`, {
        method: "POST",
        body: { id: shiftId, gate_id: gateId },
      });
      setShiftId(randomUUID());
      client.setQueryData<GateDesk>(["gate-desk", societyId], (old) =>
        old ? { ...old, shift } : old,
      );
      void client.invalidateQueries({ queryKey: ["gate-visits", societyId] });
    } catch (e) {
      setError(e);
    }
  }

  return (
    <Screen
      top={
        <>
          <View style={styles.topBar}>
            {canGoBack ? (
              <IconButton icon="arrow-left" label={t("common.back")} onPress={() => router.back()} />
            ) : null}
            <View style={styles.topTitle} />
            {profiles && profiles.length > 1 && onSwitchProfile ? (
              <IconButton
                icon="swap-horizontal"
                label={t("home.switch")}
                onPress={() => setSwitching((s) => !s)}
              />
            ) : null}
            <IconButton
              icon="account-circle-outline"
              label={t("home.profile")}
              onPress={() => router.push("/profile")}
            />
          </View>
          {switching && profiles && onSwitchProfile ? (
            <ProfileSwitcher
              profiles={profiles}
              currentProfile={currentProfile ?? null}
              onSwitch={(key) => {
                setSwitching(false);
                onSwitchProfile(key);
              }}
            />
          ) : null}
          <GateBanner online={online} />
        </>
      }
    >
      <Title style={styles.hello}>{t("gate.hello", { name: me?.user.name ?? "" })}</Title>
      {gates.length > 1 ? (
        <>
          <Label>{t("gate.chooseGate")}</Label>
          <Choices
            big
            options={gates.map((g) => ({ value: g.id, label: g.name }))}
            value={gateId}
            onChange={setSelectedGateId}
          />
        </>
      ) : gates.length === 1 ? (
        <Strong>{gates[0]!.name}</Strong>
      ) : (
        <Body>{t("gate.noGates")}</Body>
      )}
      {gates.length > 0 ? (
        <Button
          big
          label={t("gate.startShift")}
          disabled={!online || !gateId}
          onPress={start}
        />
      ) : null}
      <ErrorText error={error} />
    </Screen>
  );
}

function visitorNameLine(visit: VisitOut, kindLabel: string): string {
  const parts = [visit.visitor_name, visit.company].filter(Boolean);
  if (parts.length === 0) return kindLabel;
  return `${parts.join(" · ")} · ${kindLabel}`;
}

function WaitingRow({
  societyId,
  visit,
  flatsById,
  offsetMs,
  now,
  online,
  onEnter,
  onAskAgain,
  onCall,
}: {
  societyId: string;
  visit: VisitOut;
  flatsById: Map<string, GateFlat>;
  offsetMs: number;
  now: number;
  online: boolean;
  onEnter: () => Promise<void>;
  onAskAgain: () => Promise<void>;
  onCall: () => void;
}) {
  const { t } = useTranslation();
  const p = usePalette();
  const serverNow = now + offsetMs;
  const status = effectiveStatus(visit, serverNow);
  const left = secondsLeft(visit.expires_at, offsetMs, now);
  const showCall = canCallVisit(visit, flatsById, serverNow);
  const canAsk = canAskVisitAgain(visit, flatsById, serverNow);
  const flatLabels = visit.flats.map((f) => f.label).join(", ");
  const infoLine = visitorNameLine(visit, t(`kind.${visit.kind}`));

  const statusText =
    status === "approved"
      ? t("visitStatus.approved")
      : status === "waiting"
        ? `${t("visitStatus.waiting")} · ${formatCountdown(left)}`
        : status === "expired"
          ? t("gate.noAnswer")
          : t("gate.saidNo");

  const statusTone =
    status === "approved"
      ? "soft"
      : status === "expired"
        ? "warn"
        : status === "refused"
          ? "danger"
          : undefined;

  const footer =
    status === "approved" ? (
      <Button big disabled={!online} label={t("gate.letIn")} onPress={onEnter} />
    ) : status === "waiting" && showCall ? (
      <Button big kind="secondary" disabled={!online} label={t("gate.call")} onPress={onCall} />
    ) : status === "expired" ? (
      <Row>
        {canAsk ? (
          <Button big grow disabled={!online} label={t("gate.askAgain")} onPress={onAskAgain} />
        ) : null}
        <Button
          big
          grow
          kind={canAsk ? "secondary" : "primary"}
          disabled={!online}
          label={t("gate.call")}
          onPress={onCall}
        />
      </Row>
    ) : undefined;

  return (
    <Card
      tone={status === "approved" ? "soft" : status === "expired" ? "warn" : undefined}
      onPress={() => router.push({ pathname: "/gate/visit/[id]", params: { id: visit.id, societyId } })}
      footer={footer}
    >
      <View style={styles.rowContent}>
        {visit.photo ? <Photo uri={visit.photo.url} label={t("photo.visitor")} size={60} /> : null}
        <View style={styles.rowText}>
          <View style={styles.rowHead}>
            <Text style={[styles.flatLarge, { color: p.text }]}>{flatLabels}</Text>
            <Chip label={statusText} tone={statusTone} />
          </View>
          <Strong>{infoLine}</Strong>
          {visit.vehicle_number ? <Muted>{visit.vehicle_number}</Muted> : null}
        </View>
      </View>
    </Card>
  );
}

function InsideRow({
  societyId,
  visit,
  offsetMs,
  now,
  online,
  onLeave,
}: {
  societyId: string;
  visit: VisitOut;
  offsetMs: number;
  now: number;
  online: boolean;
  onLeave: () => Promise<void>;
}) {
  const { t } = useTranslation();
  const p = usePalette();
  const flatLabels = visit.flats.map((f) => f.label).join(", ");
  const infoLine = visitorNameLine(visit, t(`kind.${visit.kind}`));
  const mins = minutesInside(visit.entered_at, visit.arrived_at, offsetMs, now);
  const { hours, minutes } = formatDurationParts(mins);
  const durationText =
    hours === 0
      ? t("gate.inMinutes", { minutes })
      : minutes === 0
        ? t("gate.inHours", { hours })
        : t("gate.inHoursMinutes", { hours, minutes });

  return (
    <Card
      onPress={() => router.push({ pathname: "/gate/visit/[id]", params: { id: visit.id, societyId } })}
      footer={<Button big kind="secondary" disabled={!online} label={t("gate.left")} onPress={onLeave} />}
    >
      <View style={styles.rowContent}>
        {visit.photo ? <Photo uri={visit.photo.url} label={t("photo.visitor")} size={60} /> : null}
        <View style={styles.rowText}>
          <View style={styles.rowHead}>
            <Text style={[styles.flatLarge, { color: p.text }]}>{flatLabels}</Text>
            <Muted>{durationText}</Muted>
          </View>
          <Strong>{infoLine}</Strong>
          {visit.vehicle_number ? <Muted>{visit.vehicle_number}</Muted> : null}
        </View>
      </View>
    </Card>
  );
}

export function GateHomeScreen({
  societyId,
  canGoBack,
  profiles,
  currentProfile,
  onSwitchProfile,
}: Props) {
  const { t } = useTranslation();
  const p = usePalette();
  const client = useQueryClient();
  const online = useGateOnline();
  const desk = useGateDesk(societyId);
  const shift = desk.data?.shift ?? null;
  const visits = useGateVisits(societyId, Boolean(shift));
  const now = useNow(1000);
  const theme = useGateTheme();

  const [tab, setTab] = useState<"waiting" | "inside">("waiting");
  const [insideSearch, setInsideSearch] = useState("");
  const [menuOpen, setMenuOpen] = useState(false);
  useEffect(() => {
    if (!menuOpen) return;
    const sub = BackHandler.addEventListener("hardwareBackPress", () => {
      setMenuOpen(false);
      return true;
    });
    return () => sub.remove();
  }, [menuOpen]);
  const [switching, setSwitching] = useState(false);
  const [confirmation, setConfirmation] = useState<string | null>(null);
  const [actionError, setActionError] = useState<unknown>(null);

  const offsetMs = getClockOffset();
  const serverNow = now + offsetMs;

  useGateAnswerFeedback(visits.data, serverNow);

  const flatsById = useMemo(
    () => new Map((desk.data?.flats ?? []).map((f) => [f.id, f])),
    [desk.data?.flats],
  );

  const lists = useMemo(() => gateLists(visits.data ?? [], serverNow), [visits.data, serverNow]);
  const visibleInside = useMemo(
    () => (lists.inside.length > 8 ? filterInside(lists.inside, insideSearch) : lists.inside),
    [lists.inside, insideSearch],
  );

  if (desk.isPending) {
    return (
      <Screen>
        <GateBanner online={online} />
        <Body>{t("gate.loading")}</Body>
      </Screen>
    );
  }

  if (desk.error && !desk.data) {
    return (
      <Screen>
        <GateBanner online={online} />
        <ErrorText error={desk.error} />
        <Button big label={t("common.retry")} onPress={() => desk.refetch()} />
      </Screen>
    );
  }

  if (!desk.data) return null;

  if (!shift) {
    return (
      <StartShift
        societyId={societyId}
        desk={desk.data}
        online={online}
        canGoBack={canGoBack}
        profiles={profiles}
        currentProfile={currentProfile}
        onSwitchProfile={onSwitchProfile}
      />
    );
  }

  const activeShift = shift;

  function updateVisitInCache(updated: VisitOut) {
    client.setQueryData<VisitOut[]>(["gate-visits", societyId], (old) =>
      old ? old.map((v) => (v.id === updated.id ? updated : v)) : [updated],
    );
    void client.invalidateQueries({ queryKey: ["gate-visits", societyId] });
    void client.invalidateQueries({ queryKey: ["gate-shift-visits", societyId] });
  }

  async function runVisitAction(
    visit: VisitOut,
    action: "enter" | "leave" | "ask-again",
    confirmKey?: "gate.confirmedLetIn" | "gate.confirmedLeft",
  ) {
    setActionError(null);
    setConfirmation(null);
    try {
      const updated = await gateCall<VisitOut>(
        `/api/societies/${societyId}/gate/visits/${visit.id}/${action}`,
        { method: "POST" },
      );
      updateVisitInCache(updated);
      if (confirmKey) {
        const who = visit.visitor_name ?? visit.company ?? t(`kind.${visit.kind}`);
        setConfirmation(t(confirmKey, { who }));
      }
    } catch (e) {
      setActionError(e);
    }
  }

  function openCall(visit: VisitOut) {
    const unanswered = visit.flats.filter(
      (f) => f.decision === "pending" || f.decision === "no_response",
    );
    router.push({
      pathname: "/gate/visit/[id]",
      params: {
        id: visit.id,
        societyId,
        ...(unanswered.length === 1 ? { callFlatId: unanswered[0]!.flat_id } : {}),
      },
    });
  }

  function confirmEndShift() {
    Alert.alert(t("gate.endShift"), t("gate.endShiftConfirm"), [
      { text: t("common.no"), style: "cancel" },
      {
        text: t("gate.endShift"),
        style: "destructive",
        onPress: async () => {
          setActionError(null);
          try {
            await gateCall(`/api/societies/${societyId}/gate/shifts/${activeShift.id}/end`, {
              method: "POST",
            });
            setMenuOpen(false);
            client.setQueryData<GateDesk>(["gate-desk", societyId], (old) =>
              old ? { ...old, shift: null } : old,
            );
            void client.invalidateQueries({ queryKey: ["gate-desk", societyId] });
          } catch (e) {
            setActionError(e);
          }
        },
      },
    ]);
  }

  return (
    <Screen
      onRefresh={() => {
        void desk.refetch();
        void visits.refetch();
      }}
      top={
        <>
          <View style={styles.topBar}>
            {canGoBack ? (
              <IconButton icon="arrow-left" label={t("common.back")} onPress={() => router.back()} />
            ) : null}
            <View style={styles.topTitle}>
              <Title numberOfLines={1}>{activeShift.gate_name}</Title>
              <Muted numberOfLines={1}>{activeShift.guard_name}</Muted>
            </View>
            {profiles && profiles.length > 1 && onSwitchProfile ? (
              <IconButton
                icon="swap-horizontal"
                label={t("home.switch")}
                onPress={() => {
                  setMenuOpen(false);
                  setSwitching((s) => !s);
                }}
              />
            ) : null}
            <IconButton
              icon="dots-vertical"
              label={t("gate.menu")}
              onPress={() => {
                setSwitching(false);
                setMenuOpen((m) => !m);
              }}
            />
          </View>
          {switching && profiles && onSwitchProfile ? (
            <ProfileSwitcher
              profiles={profiles}
              currentProfile={currentProfile ?? null}
              onSwitch={(key) => {
                setSwitching(false);
                onSwitchProfile(key);
              }}
            />
          ) : null}
          {menuOpen ? (
            <Card>
              <Button
                big
                kind="secondary"
                icon="history"
                label={t("gate.shiftEntries")}
                onPress={() => {
                  setMenuOpen(false);
                  router.push({
                    pathname: "/gate/shift",
                    params: { societyId, shiftId: activeShift.id },
                  });
                }}
              />
              <Label>{t("gate.themeLabel")}</Label>
              <Choices<GateTheme>
                options={(["auto", "day", "night"] as const).map((value) => ({
                  value,
                  label: t(`gate.theme.${value}`),
                }))}
                value={theme.choice}
                onChange={theme.choose}
              />
              <Button
                big
                kind="secondary"
                icon="account-circle-outline"
                label={t("home.profile")}
                onPress={() => {
                  setMenuOpen(false);
                  router.push("/profile");
                }}
              />
              <Button
                big
                kind="destructive"
                disabled={!online}
                label={t("gate.endShift")}
                onPress={confirmEndShift}
              />
            </Card>
          ) : null}
          <GateBanner online={online} />
        </>
      }
    >
      <View style={styles.primaryActions}>
        <Button
          big
          grow
          disabled={!online}
          label={t("gate.newEntry")}
          onPress={() => router.push({ pathname: "/gate/entry", params: { societyId } })}
        />
        <Button
          big
          grow
          kind="secondary"
          disabled={!online}
          label={t("gate.code")}
          onPress={() => router.push({ pathname: "/gate/code", params: { societyId } })}
        />
      </View>

      {confirmation ? (
        <Card tone="soft">
          <Strong accessibilityLiveRegion="polite">{confirmation}</Strong>
        </Card>
      ) : null}
      <ErrorText error={actionError ?? visits.error} />

      <View style={styles.tabs}>
        {(
          [
            ["waiting", t("gate.waitingTab", { count: lists.waiting.length })],
            ["inside", t("gate.insideTab", { count: lists.inside.length })],
          ] as const
        ).map(([key, label]) => {
          const selected = tab === key;
          return (
            <Pressable
              key={key}
              accessibilityRole="tab"
              accessibilityState={{ selected }}
              onPress={() => setTab(key)}
              style={[
                styles.tab,
                {
                  backgroundColor: selected ? p.accent : p.card,
                  borderColor: selected ? p.accent : p.line,
                },
              ]}
            >
              <Text style={[styles.tabText, { color: selected ? p.onAccent : p.text }]}>
                {label}
              </Text>
            </Pressable>
          );
        })}
      </View>

      {tab === "waiting" ? (
        lists.waiting.length === 0 ? (
          <View style={styles.emptyState}>
            <Icon name="account-clock-outline" size={32} />
            <Body style={styles.emptyText}>{t("gate.waitingEmpty")}</Body>
          </View>
        ) : (
          lists.waiting.map((visit) => (
            <WaitingRow
              key={visit.id}
              societyId={societyId}
              visit={visit}
              flatsById={flatsById}
              offsetMs={offsetMs}
              now={now}
              online={online}
              onEnter={() => runVisitAction(visit, "enter", "gate.confirmedLetIn")}
              onAskAgain={() => runVisitAction(visit, "ask-again")}
              onCall={() => openCall(visit)}
            />
          ))
        )
      ) : (
        <>
          {lists.inside.length > 8 ? (
            <Field
              label={t("gate.searchInside")}
              value={insideSearch}
              onChangeText={setInsideSearch}
              autoCorrect={false}
            />
          ) : null}
          {visibleInside.length === 0 ? (
            <View style={styles.emptyState}>
              <Icon name="boom-gate-outline" size={32} />
              <Body style={styles.emptyText}>
                {lists.inside.length === 0 ? t("gate.insideEmpty") : t("gate.insideSearchEmpty")}
              </Body>
            </View>
          ) : (
            visibleInside.map((visit) => (
              <InsideRow
                key={visit.id}
                societyId={societyId}
                visit={visit}
                offsetMs={offsetMs}
                now={now}
                online={online}
                onLeave={() => runVisitAction(visit, "leave", "gate.confirmedLeft")}
              />
            ))
          )}
        </>
      )}
    </Screen>
  );
}

const styles = StyleSheet.create({
  topBar: { flexDirection: "row", alignItems: "center", gap: 4, minHeight: 48 },
  topTitle: { flex: 1 },
  hello: { fontSize: 26, lineHeight: 34 },
  primaryActions: { flexDirection: "row", gap: 8, alignItems: "stretch" },
  tabs: { flexDirection: "row", gap: 8 },
  tab: {
    flex: 1,
    minHeight: 56,
    borderRadius: radius.small,
    borderWidth: 1,
    paddingHorizontal: 12,
    paddingVertical: 8,
    alignItems: "center",
    justifyContent: "center",
  },
  tabText: { fontFamily: type.bold, fontSize: 17, lineHeight: 24, textAlign: "center" },
  rowContent: { flexDirection: "row", gap: 12, alignItems: "center" },
  rowText: { flex: 1, gap: 4 },
  rowHead: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" },
  flatLarge: { fontFamily: type.heading, fontSize: 22, lineHeight: 28 },
  emptyState: { alignItems: "center", gap: 8, paddingVertical: 28, paddingHorizontal: 16 },
  emptyText: { textAlign: "center" },
});
