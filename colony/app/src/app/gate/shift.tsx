import { router, useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";
import { StyleSheet, View } from "react-native";

import type { VisitOut } from "../../api/types";
import { formatTime } from "../../features/format";
import { GateBanner } from "../../features/GateBits";
import { Header } from "../../features/TopBar";
import { useGateDesk, useGateOnline, useShiftVisits } from "../../gate/queries";
import { useProfiles } from "../../session";
import { Body, Card, Chip, ErrorText, Muted, Photo, Screen, Strong } from "../../ui";

function Entry({ societyId, visit }: { societyId: string; visit: VisitOut }) {
  const { t } = useTranslation();
  const times = [
    `${t("gate.came")} ${formatTime(visit.arrived_at)}`,
    visit.entered_at && `${t("gate.letIn")} ${formatTime(visit.entered_at)}`,
    visit.left_at && `${t("gate.left")} ${formatTime(visit.left_at)}`,
  ].filter(Boolean);

  return (
    <Card
      onPress={() =>
        router.push({ pathname: "/gate/visit/[id]", params: { id: visit.id, societyId } })
      }
    >
      <View style={styles.row}>
        {visit.photo ? <Photo uri={visit.photo.url} label={t("photo.visitor")} size={56} /> : null}
        <View style={styles.body}>
          <View style={styles.head}>
            <Strong style={{ flex: 1 }}>{visit.flats.map((f) => f.label).join(", ")}</Strong>
            <Chip label={t(`visitStatus.${visit.status}`)} tone="soft" />
          </View>
          <Body>{visit.visitor_name ?? visit.company ?? t(`kind.${visit.kind}`)}</Body>
          {visit.vehicle_number ? <Muted>{visit.vehicle_number}</Muted> : null}
          <Muted>{times.join(" · ")}</Muted>
        </View>
      </View>
    </Card>
  );
}

export default function ShiftEntries() {
  const { t } = useTranslation();
  const params = useLocalSearchParams<{ societyId?: string; shiftId?: string }>();
  const { profile } = useProfiles();
  const societyId = params.societyId ?? profile?.societyId ?? "";
  const online = useGateOnline();
  const desk = useGateDesk(societyId);
  const shift = desk.data?.shift ?? null;
  const shiftId = params.shiftId ?? shift?.id;
  const list = useShiftVisits(societyId, shiftId);

  return (
    <Screen
      onRefresh={() => void list.refetch()}
      top={
        <>
          <Header title={t("gate.shiftEntries")} />
          <GateBanner online={online} />
        </>
      }
    >
      {shift ? (
        <Muted>
          {shift.gate_name} · {shift.guard_name} · {formatTime(shift.started_at)}
        </Muted>
      ) : null}
      <ErrorText error={list.error} />
      {list.data?.length === 0 ? <Body>{t("gate.shiftEmpty")}</Body> : null}
      {list.data?.map((visit) => <Entry key={visit.id} societyId={societyId} visit={visit} />)}
    </Screen>
  );
}

const styles = StyleSheet.create({
  row: { flexDirection: "row", gap: 12, alignItems: "center" },
  body: { flex: 1, gap: 4 },
  head: { flexDirection: "row", alignItems: "center", gap: 8 },
});
