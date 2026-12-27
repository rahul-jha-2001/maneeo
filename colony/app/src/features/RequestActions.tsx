import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert } from "react-native";

import type { RequestDetail, RequestStatus, WorkerOut } from "../api/types";
import { api } from "../session";
import { Body, Button, Card, Choices, ErrorText, Field, Loadable, Strong } from "../ui";
import { useGet, useSend } from "./api";
import { dayFromNow, formatDate } from "./format";
import { PhotoPicker, uploadPhotos, type Picked } from "./PhotoPicker";

type Step = "visited" | "waiting" | "done" | "closed" | "cancelled";
type Waiting = "part" | "resident" | "vendor" | "approval";

const isStep = (s: RequestStatus): s is Step => s !== "queued" && s !== "assigned";

/** Shows only what the server says this person may do (``allowed``). */
export function RequestActions({ societyId, request }: { societyId: string; request: RequestDetail }) {
  const { t } = useTranslation();
  const { allowed, version } = request;
  const url = `/api/societies/${societyId}/requests/${request.id}`;
  const [note, setNote] = useState("");
  const [photos, setPhotos] = useState<Picked[]>([]);
  const [waitingFor, setWaitingFor] = useState<Waiting | null>(null);
  const [expected, setExpected] = useState<string | null>(null);
  const [asking, setAsking] = useState(false);
  const [internal, setInternal] = useState(false);
  const [assigning, setAssigning] = useState(false);
  const workers = useGet<WorkerOut[]>(assigning ? `/api/societies/${societyId}/workers` : null);

  const clear = () => {
    setNote("");
    setPhotos([]);
    setAsking(false);
    setAssigning(false);
    setInternal(false);
  };
  const status = useSend(async (step: Step) => {
    const photoIds = await uploadPhotos(societyId, photos);
    await api(`${url}/status`, {
      method: "POST",
      body: {
        version,
        status: step,
        waiting_for: step === "waiting" ? waitingFor : null,
        expected_on: step === "waiting" ? expected : null,
        note: note.trim() || null,
        photo_ids: photoIds,
      },
    });
    clear();
  });
  const comment = useSend(async () => {
    const photoIds = await uploadPhotos(societyId, photos);
    await api(`${url}/comments`, {
      method: "POST",
      body: { note: note.trim(), is_internal: internal, photo_ids: photoIds },
    });
    clear();
  });
  const reopen = useSend(async () => {
    await api(`${url}/reopen`, { method: "POST", body: { version, note: note.trim() } });
    clear();
  });
  const assign = useSend(async (membershipId: string) => {
    await api(`${url}/assign`, {
      method: "POST",
      body: { version, membership_id: membershipId, note: note.trim() || null },
    });
    setNote("");
    setAssigning(false);
  });
  const rate = useSend((rating: number) => api(`${url}/rating`, { method: "PUT", body: { rating } }));
  const quiet = () => undefined;
  const take = (step: Step) => void status.mutateAsync(step).catch(quiet);
  const confirmCancel = () =>
    Alert.alert(t("request.to.cancelled"), t("common.confirm"), [
      { text: t("common.no"), style: "cancel" },
      { text: t("common.yes"), style: "destructive", onPress: () => take("cancelled") },
    ]);

  return (
    <>
      {allowed.rate ? (
        <Card>
          <Strong>{t("request.rate")}</Strong>
          <Choices
            options={[1, 2, 3, 4, 5].map((n) => ({ value: n, label: String(n) }))}
            value={request.rating}
            onChange={(n) => rate.mutate(n)}
          />
          <ErrorText error={rate.error} />
        </Card>
      ) : null}
      <Card>
        <Field label={t("request.note")} value={note} onChangeText={setNote} multiline maxLength={4000} />
        <PhotoPicker value={photos} onChange={setPhotos} />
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
        <Button kind="secondary" label={t("request.send_comment")} disabled={!note.trim()} onPress={() => comment.mutateAsync().catch(quiet)} />

        {/* Every other action shows its note to residents, so an office-only note hides them. */}
        {internal ? null : (
          <>
            {allowed.assign ? (
              assigning ? (
                <Loadable query={workers} empty={!workers.data?.length}>
                  <Body>{t("request.chooseWorker")}</Body>
                  {workers.data?.map((w) => (
                    <Button
                      key={w.membership_id}
                      kind={w.category_ids.includes(request.category_id) ? "primary" : "secondary"}
                      label={`${w.name} · ${t("request.jobsOpen", { count: w.open_jobs })}`}
                      onPress={() => assign.mutateAsync(w.membership_id).catch(quiet)}
                    />
                  ))}
                </Loadable>
              ) : (
                <Button label={t("request.assign")} onPress={() => setAssigning(true)} />
              )
            ) : null}

            {asking ? (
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
                <Button
                  label={t("common.save")}
                  disabled={!waitingFor}
                  onPress={() => status.mutateAsync("waiting").catch(quiet)}
                />
              </>
            ) : null}
            {allowed.statuses.filter(isStep).filter((step) => !asking || step === "waiting").map((step) =>
              step === "waiting" ? (
                <Button key={step} big kind="secondary" label={t(asking ? "common.back" : "request.to.waiting")} onPress={() => setAsking(!asking)} />
              ) : (
                <Button
                  key={step}
                  big={step !== "cancelled"}
                  kind={step === "cancelled" ? "danger" : "primary"}
                  label={t(`request.to.${step}`)}
                  onPress={() => (step === "cancelled" ? confirmCancel() : take(step))}
                />
              ),
            )}

            {allowed.reopen ? (
              <>
                <Body>{t("request.reason")}</Body>
                <Button kind="secondary" label={t("request.reopen")} disabled={!note.trim()} onPress={() => reopen.mutateAsync().catch(quiet)} />
              </>
            ) : null}
          </>
        )}
        <ErrorText error={status.error ?? comment.error ?? reopen.error ?? assign.error} />
      </Card>
    </>
  );
}
