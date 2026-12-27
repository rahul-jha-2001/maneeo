import { useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";
import { Alert } from "react-native";

import type { AttendanceRow } from "../../api/types";
import { useGet, useSend } from "../../features/api";
import { attendanceBody, indiaDay, type Tap } from "../../features/attendance";
import { formatDate, formatTime } from "../../features/format";
import { PersonName } from "../../features/PersonName";
import { Header } from "../../features/TopBar";
import { can } from "../../home/access";
import { api, useProfiles } from "../../session";
import { Body, Button, Card, ErrorText, Loadable, Muted, Row, Screen, Strong } from "../../ui";
import { useNow } from "../../ui/useNow";

export default function Attendance() {
  const { t } = useTranslation();
  const { societyId } = useLocalSearchParams<{ societyId: string }>();
  const day = indiaDay(useNow(30_000));
  const rows = useGet<AttendanceRow[]>(`/api/societies/${societyId}/attendance`, { day }, 30_000);
  return (
    <Screen onRefresh={() => void rows.refetch()}>
      <Header title={t("attendance.title")} />
      <Muted>{formatDate(`${day}T12:00:00`)}</Muted>
      <Loadable query={rows} empty={!rows.data?.length}>
        {rows.data?.map((row) => (
          <Staff key={row.role_id} societyId={societyId} day={day} row={row} />
        ))}
      </Loadable>
    </Screen>
  );
}

function Staff({ societyId, day, row }: { societyId: string; day: string; row: AttendanceRow }) {
  const { t } = useTranslation();
  const { me } = useProfiles();
  const save = useSend((tap: Tap) =>
    api(`/api/societies/${societyId}/attendance/${row.role_id}/${day}`, {
      method: "PUT",
      body: attendanceBody(row, tap, new Date().toISOString()),
    }),
  );
  const tap = (what: Tap) => save.mutateAsync(what).catch(() => undefined);
  // Nobody marks their own attendance, except an admin.
  const mayMark = row.user_id !== me?.user.id || can(me, societyId, "admins");
  const undo = () =>
    Alert.alert(t("attendance.undo"), t("common.confirm"), [
      { text: t("common.no"), style: "cancel" },
      { text: t("common.yes"), onPress: () => void tap("undo") },
    ]);

  return (
    <Card>
      <Strong>
        <PersonName societyId={societyId} id={row.user_id}>
          {row.name}
        </PersonName>
      </Strong>
      <Muted>{t(`person.role.${row.role}`)}</Muted>
      {row.came_at ? <Body>{t("attendance.cameAt", { time: formatTime(row.came_at) })}</Body> : null}
      {row.left_at ? <Body>{t("attendance.leftAt", { time: formatTime(row.left_at) })}</Body> : null}
      {row.note ? <Muted>{row.note}</Muted> : null}
      {mayMark ? (
        <Row>
          {row.came_at ? null : <Button big grow label={t("attendance.came")} onPress={() => tap("came")} />}
          {row.came_at && !row.left_at ? (
            <Button big grow label={t("attendance.left")} onPress={() => tap("left")} />
          ) : null}
          {row.came_at ? <Button kind="secondary" label={t("attendance.undo")} onPress={undo} /> : null}
        </Row>
      ) : null}
      <ErrorText error={save.error} />
    </Card>
  );
}
