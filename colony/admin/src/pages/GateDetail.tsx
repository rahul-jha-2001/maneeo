import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useParams } from "@tanstack/react-router";
import { useState, type ReactNode } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { BackLink } from "../ui/BackLink";
import { Flags, Loaded, PageHead } from "../ui/components";
import { errorText } from "../ui/errors";
import { formatDateTime, withOffset } from "../ui/format";
import { Field, FormError, SubmitButton } from "../ui/form";
import { useAction } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";
import { required } from "../ui/schema";
import {
  effectiveFlatDecision,
  effectiveVisitStatus,
  timeLeftWords,
  useExpiryClock,
} from "../ui/visitWait";

const FIELDS = [
  "visitor_name",
  "visitor_phone",
  "vehicle_number",
  "company",
  "party_size",
  "left_at",
] as const;
type Entry = Schemas["RegisterDetail"];

export function GateDetail() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const { visitId = "" } = useParams({ strict: false });
  const query = useQuery({
    queryKey: [society.id, "visit", visitId],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/register/{visit_id}", {
          params: { path: { society_id: society.id, visit_id: visitId } },
        }),
      ),
  });
  return (
    <>
      <BackLink to="/p/$societyId/gate" params={{ societyId: society.id }}>
        {t("common.back")}
      </BackLink>
      <Loaded query={query}>{(entry) => <View entry={entry} societyId={society.id} />}</Loaded>
    </>
  );
}

function VisitorPhoto({ url }: { url?: string }) {
  const { t } = useTranslation();
  const [failed, setFailed] = useState(false);
  if (!url || failed) {
    return <p className="hint">{t(url ? "gate.photoFailed" : "gate.noPhoto")}</p>;
  }
  return (
    <img
      className="visitor-photo"
      src={url}
      alt={t("gate.photoOf")}
      onError={() => setFailed(true)}
    />
  );
}

function View({ entry, societyId }: { entry: Entry; societyId: string }) {
  const { t } = useTranslation();
  const now = useExpiryClock(entry.status === "waiting" ? [entry.expires_at] : []);
  const status = effectiveVisitStatus(entry.status, entry.expires_at, now);
  const time = (value: string | null) => (value ? formatDateTime(value) : null);
  const facts: [string, ReactNode][] = [
    [t("gate.type"), t(`kind.${entry.kind}`)],
    [t("field.visitor_phone"), entry.visitor_phone],
    [t("field.company"), entry.company],
    [t("field.vehicle_number"), entry.vehicle_number],
    [t("field.party_size"), entry.party_size],
    [t("gate.gate"), entry.gate_name],
    [
      t("gate.guard"),
      entry.guard_name && <PersonLink id={entry.guard_user_id} name={entry.guard_name} />,
    ],
    [t("gate.arrived"), time(entry.arrived_at)],
    [t("gate.entered"), time(entry.entered_at)],
    [t("gate.left"), time(entry.left_at)],
  ];
  return (
    <>
      <PageHead title={entry.visitor_name ?? t("gate.noName")}>
        <span className={status === "waiting" ? "chip status-waiting" : "chip"}>
          {t(`visitStatus.${status}`)}
        </span>
        {status === "waiting" && (
          <span className="hint">{timeLeftWords(t, entry.expires_at, now)}</span>
        )}
      </PageHead>
      {entry.details_removed && <p className="notice">{t("gate.removed")}</p>}
      <Flags flags={entry.flags} explain />
      <div className="columns wide-left">
        <div>
          <section className="panel">
            {!entry.details_removed && <VisitorPhoto url={entry.photo?.url} />}
            <dl>
              {facts.map(([label, value]) =>
                value != null && value !== "" ? (
                  <div key={label}>
                    <dt>{label}</dt>
                    <dd>{value}</dd>
                  </div>
                ) : null,
              )}
            </dl>
          </section>
          <section className="panel">
            <h2>{t("gate.answers")}</h2>
            <ul>
              {entry.flats.map((flat) => (
                <li key={flat.flat_id}>
                  <strong>{flat.label}</strong>:{" "}
                  {t(`decision.${effectiveFlatDecision(flat.decision, status)}`)}{" "}
                  {flat.decided_via && t(`via.${flat.decided_via}`)}
                  {flat.decided_by && (
                    <>
                      , <PersonLink id={flat.decided_by_user_id} name={flat.decided_by} />
                    </>
                  )}
                  {flat.decided_at && `, ${formatDateTime(flat.decided_at)}`}
                  {flat.resident_check && `. ${t(`check.${flat.resident_check}`)}`}
                </li>
              ))}
            </ul>
          </section>
          <section className="panel">
            <h2>{t("gate.history")}</h2>
            <ol className="timeline">
              {entry.events.map((event, i) => (
                <li key={i}>
                  <p>
                    <strong>
                      {t(`event.${event.kind}`)}
                      {event.flat_label && ` (${event.flat_label})`}
                    </strong>{" "}
                    <span className="hint">
                      {formatDateTime(event.occurred_at)},{" "}
                      <PersonLink id={event.by_user_id} name={event.by} />
                    </span>
                  </p>
                </li>
              ))}
            </ol>
          </section>
        </div>
        <section className="panel">
          <h2>{t("gate.corrections")}</h2>
          <ul>
            {entry.corrections.map((c, i) => (
              <li key={i}>
                <strong>
                  {t(`field.${c.field}`)}:{" "}
                  {c.new_value && c.field === "left_at" ? formatDateTime(c.new_value) : c.new_value}
                </strong>
                <span className="sub">
                  {c.reason} (<PersonLink id={c.by_user_id} name={c.by} />,{" "}
                  {formatDateTime(c.created_at)})
                </span>
              </li>
            ))}
          </ul>
          {!entry.details_removed && <Correct entry={entry} societyId={societyId} />}
        </section>
      </div>
    </>
  );
}

const schema = z.object({
  field: z.enum(FIELDS),
  new_value: required.max(200),
  reason: required.max(200),
});

function Correct({ entry, societyId }: { entry: Entry; societyId: string }) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(schema),
    defaultValues: { field: "visitor_name" as const, new_value: "", reason: "" },
  });
  const field = useWatch({ control: form.control, name: "field" });
  const add = useAction(
    (values: z.infer<typeof schema>) =>
      call(
        api.POST("/api/societies/{society_id}/register/{visit_id}/corrections", {
          params: { path: { society_id: societyId, visit_id: entry.id } },
          body: {
            ...values,
            new_value: values.field === "left_at" ? withOffset(values.new_value) : values.new_value,
          },
        }),
      ),
    () => form.reset(),
    t("done.correction"),
  );
  const errors = form.formState.errors;
  return (
    <form onSubmit={form.handleSubmit((v) => add.mutate(v))} noValidate>
      <h3>{t("gate.addCorrection")}</h3>
      <p className="hint">{t("gate.correctionHint")}</p>
      <Field label={t("gate.field")}>
        <select {...form.register("field", { onChange: () => form.setValue("new_value", "") })}>
          {FIELDS.map((value) => (
            <option key={value} value={value}>
              {t(`field.${value}`)}
            </option>
          ))}
        </select>
      </Field>
      <Field label={t("gate.newValue")} error={errors.new_value?.message}>
        <input
          type={field === "left_at" ? "datetime-local" : field === "party_size" ? "number" : "text"}
          {...form.register("new_value")}
        />
      </Field>
      <Field label={t("gate.reason")} error={errors.reason?.message}>
        <input {...form.register("reason")} />
      </Field>
      <FormError message={add.error ? errorText(t, add.error) : null} />
      <SubmitButton busy={add.isPending}>{t("gate.addCorrection")}</SubmitButton>
    </form>
  );
}
