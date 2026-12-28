import { router } from "expo-router";
import { useTranslation } from "react-i18next";
import { Pressable, StyleSheet, View } from "react-native";

import type { RequestSummary } from "../api/types";
import { useProfiles } from "../session";
import { Chip, Muted, Row, Strong } from "../ui";
import { usePalette } from "../ui/theme";
import { formatDate } from "./format";

/** Green means finished, amber means held up; the rest is only said. */
export const statusTone = (status: RequestSummary["status"]) =>
  status === "done" ? "soft" : status === "waiting" ? "warn" : undefined;

export function RequestChips({ request }: { request: RequestSummary }) {
  const { t } = useTranslation();
  return (
    <>
      <Chip label={t(`request.status.${request.status}`)} tone={statusTone(request.status)} />
      {request.waiting_for ? <Chip label={t(`request.waiting.${request.waiting_for}`)} /> : null}
      {request.priority === "urgent" ? <Chip label={t("request.urgent")} tone="warn" /> : null}
      {request.is_overdue ? <Chip label={t("request.overdue")} tone="danger" /> : null}
    </>
  );
}

/** One request in a list. Goes inside a Group. */
export function RequestCard({ societyId, request }: { societyId: string; request: RequestSummary }) {
  const { t } = useTranslation();
  const p = usePalette();
  const { me } = useProfiles();
  // A worker knows their own jobs are theirs.
  const worker = request.worker_user_id === me?.user.id ? null : request.worker_name;
  // Once the work is over nobody is waiting for a day any more.
  const over = ["done", "closed", "cancelled"].includes(request.status);
  return (
    <Pressable
      accessibilityRole="button"
      onPress={() => router.push({ pathname: "/requests/[id]", params: { id: request.id, societyId } })}
      style={({ pressed }) => [styles.row, pressed && { backgroundColor: p.raised }]}
    >
        <Strong numberOfLines={2}>{request.title}</Strong>
        <Muted>
          {[request.place, request.category, worker].filter(Boolean).join(" · ")}
        </Muted>
        <View style={styles.chips}>
          <Row>
            <RequestChips request={request} />
            {over ? null : (
              <Muted>
                {request.expected_on
                  ? t("request.expected", { date: formatDate(request.expected_on) })
                  : t("request.due", { date: formatDate(request.due_at) })}
              </Muted>
            )}
          </Row>
        </View>
    </Pressable>
  );
}

const styles = StyleSheet.create({ row: { padding: 14 }, chips: { marginTop: 6 } });
