import { useState, type ReactNode } from "react";
import { useTranslation } from "react-i18next";
import { Alert, Pressable, View } from "react-native";

import type { RequestDetail, RequestStatus, WorkerOut } from "../api/types";
import { api, useProfiles } from "../session";
import { Body, Button, Card, Choices, ErrorText, Field, Icon, Loadable, Muted, Strong } from "../ui";
import { usePalette } from "../ui/theme";
import { useGet, useSend } from "./api";
import { dayFromNow, formatDate } from "./format";
import { PhotoPicker, uploadPhotos, type Picked } from "./PhotoPicker";

type Step = "visited" | "waiting" | "done" | "closed" | "cancelled";
type Waiting = "part" | "resident" | "vendor" | "approval";
/** The one step that is open, with its own fields. */
type Panel = "assign" | "waiting" | "done" | "reopen" | null;

const isStep = (s: RequestStatus): s is Step => s !== "queued" && s !== "assigned";

function useNote() {
  const [note, setNote] = useState("");
  const [photos, setPhotos] = useState<Picked[]>([]);
  const clear = () => {
    setNote("");
    setPhotos([]);
  };
  return { note, setNote, photos, setPhotos, clear };
}

function Stars({ value, onChange }: { value: number | null; onChange: (n: number) => void }) {
  const { t } = useTranslation();
  const p = usePalette();
  return (
    <View style={{ flexDirection: "row" }}>
      {[1, 2, 3, 4, 5].map((n) => (
        <Pressable
          key={n}
          accessibilityRole="button"
          accessibilityLabel={t("request.stars", { n })}
          accessibilityState={{ selected: n === value }}
          onPress={() => onChange(n)}
          style={{ width: 52, height: 52, alignItems: "center", justifyContent: "center" }}
        >
          <Icon name={n <= (value ?? 0) ? "star" : "star-outline"} size={36} color={p.accent} />
        </Pressable>
      ))}
    </View>
  );
}

/**
 * Shows only what the server says this person may do (``allowed``): the next step first, then
 * ``children`` (the history), then the comment box, and cancelling last.
 */
export function RequestActions({
  societyId,
  request,
  children,
}: {
  societyId: string;
  request: RequestDetail;
  children?: ReactNode;
}) {
  const { t } = useTranslation();
  const { me } = useProfiles();
  const { allowed, version, closes_at } = request;
  const url = `/api/societies/${societyId}/requests/${request.id}`;
  const step = useNote();
  const remark = useNote();
  const [panel, setPanel] = useState<Panel>(null);
  const [commenting, setCommenting] = useState(false);
  const [internal, setInternal] = useState(false);
  const [waitingFor, setWaitingFor] = useState<Waiting | null>(null);
  const [expected, setExpected] = useState<string | null>(null);
  const workers = useGet<WorkerOut[]>(panel === "assign" ? `/api/societies/${societyId}/workers` : null);

  const open = (next: Panel) => {
    step.clear();
    setPanel(next);
  };
  const status = useSend(async (to: Step) => {
    const noted = to === "waiting" || to === "done";
    const photoIds = noted ? await uploadPhotos(societyId, step.photos) : [];
    await api(`${url}/status`, {
      method: "POST",
      body: {
        version,
        status: to,
        waiting_for: to === "waiting" ? waitingFor : null,
        expected_on: to === "waiting" ? expected : null,
        note: (noted && step.note.trim()) || null,
        photo_ids: photoIds,
      },
    });
    open(null);
  });
  const comment = useSend(async () => {
    const photoIds = await uploadPhotos(societyId, remark.photos);
    await api(`${url}/comments`, {
      method: "POST",
      body: { note: remark.note.trim(), is_internal: internal, photo_ids: photoIds },
    });
    remark.clear();
    setInternal(false);
    setCommenting(false);
  });
  const reopen = useSend(async () => {
    await api(`${url}/reopen`, { method: "POST", body: { version, note: step.note.trim() } });
    open(null);
  });
  const assign = useSend(async (roleId: string) => {
    await api(`${url}/assign`, {
      method: "POST",
      body: { version, role_id: roleId, note: step.note.trim() || null },
    });
    open(null);
  });
  const rate = useSend((rating: number) => api(`${url}/rating`, { method: "PUT", body: { rating } }));
  const quiet = () => undefined;
  const take = (to: Step) => status.mutateAsync(to).catch(quiet);
  const confirmCancel = () =>
    Alert.alert(t("request.to.cancelled"), t("common.confirm"), [
      { text: t("common.no"), style: "cancel" },
      { text: t("common.yes"), style: "destructive", onPress: () => void take("cancelled") },
    ]);

  const steps = allowed.statuses.filter(isStep).filter((s) => s !== "cancelled");
  // Only the likely next step is solid green.
  const next = steps.find((s) => s !== "waiting");
  const canCancel = allowed.statuses.includes("cancelled");
  const cancelFailed = status.variables === "cancelled";
  const hasNext = allowed.rate || allowed.assign || allowed.reopen || steps.length > 0;
  const stepError = (cancelFailed ? null : status.error) ?? reopen.error ?? assign.error;
  // The worker speaks for themselves; anyone else records that the visit happened.
  const label = (s: Step) =>
    s === "visited" && request.worker_user_id !== me?.user.id ? t("request.markVisited") : t(`request.to.${s}`);
  const back = <Button kind="secondary" label={t("common.back")} onPress={() => open(null)} />;

  return (
    <>
      {hasNext ? (
        <Card>
          {panel === "assign" ? (
            <>
              <Field label={t("request.note")} value={step.note} onChangeText={step.setNote} multiline maxLength={4000} />
              <Loadable query={workers} empty={!workers.data?.length}>
                <Body>{t("request.chooseWorker")}</Body>
                {workers.data?.map((w) => (
                  <Button
                    key={w.role_id}
                    kind={w.category_ids.includes(request.category_id) ? "primary" : "secondary"}
                    label={`${w.name} · ${t("request.jobsOpen", { count: w.open_jobs })}`}
                    onPress={() => assign.mutateAsync(w.role_id).catch(quiet)}
                  />
                ))}
              </Loadable>
              {back}
            </>
          ) : panel === "waiting" ? (
            <>
              <Body>{t("request.waitingFor")}</Body>
              <Choices
                options={(["part", "resident", "vendor", "approval"] as const).map((w) => ({
                  value: w,
                  label: t(`request.waiting.${w}`),
                }))}
                value={waitingFor}
                onChange={setWaitingFor}
              />
              <Body>{t("request.expectedOn")}</Body>
              <Choices
                options={[0, 1, 2, 3, 7, 14].map((days) => ({
                  value: dayFromNow(days),
                  label: days === 0 ? t("request.today") : days === 1 ? t("request.tomorrow") : formatDate(dayFromNow(days)),
                }))}
                value={expected}
                onChange={(day) => setExpected(day === expected ? null : day)}
              />
              <Field label={t("request.note")} value={step.note} onChangeText={step.setNote} multiline maxLength={4000} />
              <PhotoPicker value={step.photos} onChange={step.setPhotos} />
              <Button label={t("common.save")} disabled={!waitingFor} onPress={() => take("waiting")} />
              {back}
            </>
          ) : panel === "done" ? (
            <>
              <Field label={t("request.note")} value={step.note} onChangeText={step.setNote} multiline maxLength={4000} />
              <PhotoPicker value={step.photos} onChange={step.setPhotos} />
              <Button big label={t("request.to.done")} onPress={() => take("done")} />
              {back}
            </>
          ) : panel === "reopen" ? (
            <>
              <Field label={t("request.stillWrong")} value={step.note} onChangeText={step.setNote} multiline maxLength={4000} />
              <Button
                big
                label={t("common.send")}
                disabled={!step.note.trim()}
                onPress={() => reopen.mutateAsync().catch(quiet)}
              />
              {back}
            </>
          ) : (
            <>
              {closes_at && (allowed.reopen || steps.includes("closed")) ? (
                <Muted>{t("request.closesBy", { date: formatDate(closes_at) })}</Muted>
              ) : null}
              {allowed.assign ? (
                <Button
                  kind={request.worker_name ? "secondary" : "primary"}
                  label={t(request.worker_name ? "request.changeWorker" : "request.assign")}
                  onPress={() => open("assign")}
                />
              ) : null}
              {steps.map((s) => (
                <Button
                  key={s}
                  big
                  kind={s === next ? "primary" : "secondary"}
                  label={label(s)}
                  onPress={() => (s === "waiting" || s === "done" ? open(s) : take(s))}
                />
              ))}
              {allowed.reopen ? (
                <Button big kind="secondary" label={t("request.notFixed")} onPress={() => open("reopen")} />
              ) : null}
              {allowed.rate ? (
                <>
                  <Strong>{t("request.rate")}</Strong>
                  <Stars value={request.rating} onChange={(n) => rate.mutate(n)} />
                  <ErrorText error={rate.error} />
                </>
              ) : null}
            </>
          )}
          <ErrorText error={stepError} />
        </Card>
      ) : null}

      {children}

      {commenting ? (
        <Card>
          <Field label={t("request.note")} value={remark.note} onChangeText={remark.setNote} multiline maxLength={4000} />
          <PhotoPicker value={remark.photos} onChange={remark.setPhotos} />
          {allowed.comment_internally ? (
            <Choices
              options={[
                { value: "no", label: t("request.everyone") },
                { value: "yes", label: t("request.internal") },
              ]}
              value={internal ? "yes" : "no"}
              onChange={(v) => setInternal(v === "yes")}
            />
          ) : null}
          <Button label={t("request.send_comment")} disabled={!remark.note.trim()} onPress={() => comment.mutateAsync().catch(quiet)} />
          <Button kind="secondary" label={t("common.back")} onPress={() => setCommenting(false)} />
          <ErrorText error={comment.error} />
        </Card>
      ) : (
        <Button kind="secondary" icon="message-text-outline" label={t("request.addComment")} onPress={() => setCommenting(true)} />
      )}

      {canCancel ? <Button kind="destructive" label={t("request.to.cancelled")} onPress={confirmCancel} /> : null}
      {cancelFailed ? <ErrorText error={status.error} /> : null}
    </>
  );
}
