import { useQuery } from "@tanstack/react-query";
import { router } from "expo-router";
import { useTranslation } from "react-i18next";
import { Alert, View } from "react-native";

import { formatTime } from "../../features/format";
import { Header } from "../../features/TopBar";
import { useGate } from "../../gate/context";
import type { LocalVisit } from "../../gate/visitState";
import { Body, Button, Card, Muted, Screen, Strong } from "../../ui";

function Entry({ visit }: { visit: LocalVisit }) {
  const { t } = useTranslation();
  const times = [
    `${t("gate.came")} ${formatTime(visit.arrivedAt)}`,
    visit.enteredAt && `${t("gate.entered")} ${formatTime(visit.enteredAt)}`,
    visit.leftAt && `${t("gate.left")} ${formatTime(visit.leftAt)}`,
  ].filter(Boolean);
  return (
    <Card>
      <Strong>{visit.flats.map((f) => f.label).join(", ")}</Strong>
      <Body>{visit.visitorName ?? visit.company ?? t(`kind.${visit.kind}`)}</Body>
      {visit.vehicle ? <Muted>{visit.vehicle}</Muted> : null}
      <Muted>{times.join("\n")}</Muted>
      {visit.enteredAt ? null : (
        <Muted>{t(visit.status === "refused" ? "gate.turnedAway" : "gate.notEntered")}</Muted>
      )}
    </Card>
  );
}

export default function ShiftEntries() {
  const { t } = useTranslation();
  const { engine, state } = useGate();
  const shift = state.shift;
  const list = useQuery({
    queryKey: ["gate-shift", shift?.id],
    queryFn: () => engine.shiftVisits(shift!),
    enabled: shift !== null,
    networkMode: "always", // without internet it answers from the phone
    gcTime: 0,
  });
  const confirmEnd = () =>
    Alert.alert(t("gate.endShift"), t("common.confirm"), [
      { text: t("common.no"), style: "cancel" },
      {
        text: t("common.yes"),
        onPress: async () => {
          await engine.endShift();
          router.back();
        },
      },
    ]);
  return (
    <Screen
      top={<Header title={t("gate.shiftEntries")} />}
      bottom={
        <View style={{ paddingHorizontal: 16, paddingVertical: 10 }}>
          <Button big kind="danger" label={t("gate.endShift")} onPress={confirmEnd} />
        </View>
      }
    >
      {shift ? (
        <Muted>
          {shift.guardName} · {formatTime(shift.startedAt)}
        </Muted>
      ) : null}
      {state.online ? null : <Body>{t("gate.shiftOffline")}</Body>}
      {list.data?.length === 0 ? <Body>{t("gate.shiftEmpty")}</Body> : null}
      {list.data?.map((visit) => <Entry key={visit.id} visit={visit} />)}
    </Screen>
  );
}
