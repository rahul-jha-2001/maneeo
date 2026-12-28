import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useParams } from "@tanstack/react-router";
import { createContext, type ReactNode, useContext, useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { Trans, useTranslation } from "react-i18next";
import { z } from "zod";

import { api, ApiError, call } from "../api/client";
import { uploadPhotos } from "../api/files";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { BackLink } from "../ui/BackLink";
import { Loaded, PageHead, RequestStatus } from "../ui/components";
import { errorText } from "../ui/errors";
import { formatDate, formatDateTime } from "../ui/format";
import { Check, Field, FormError, SubmitButton } from "../ui/form";
import { useAction } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";
import { required, textOrNull } from "../ui/schema";

type Detail = Schemas["RequestDetail"];
interface Props {
  request: Detail;
  societyId: string;
}

const paths = (societyId: string, requestId: string) => ({
  society_id: societyId,
  request_id: requestId,
});

/** Somebody else moved the request on. Kept above the forms, which may change or go away. */
const StaleContext = createContext<(error: unknown) => void>(() => {});

const isStale = (error: unknown) =>
  error instanceof ApiError && ["request_changed", "status_not_allowed"].includes(error.code);

function useRequestAction<V, R>(
  action: (values: V) => Promise<R>,
  said: string,
  done?: () => void,
) {
  const report = useContext(StaleContext);
  return useAction(async (values: V) => {
    report(null);
    try {
      return await action(values);
    } catch (error) {
      if (isStale(error)) report(error);
      throw error;
    }
  }, done, said);
}

export function RequestDetail() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const { requestId = "" } = useParams({ strict: false });
  const query = useQuery({
    queryKey: [society.id, "request", requestId],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/requests/{request_id}", {
          params: { path: paths(society.id, requestId) },
        }),
      ),
    refetchInterval: 30_000,
  });
  return (
    <>
      <BackLink to="/p/$societyId/requests" params={{ societyId: society.id }}>
        {t("common.back")}
      </BackLink>
      <Loaded query={query}>
        {(request) => <View request={request} societyId={society.id} />}
      </Loaded>
    </>
  );
}

function View({ request, societyId }: Props) {
  const { t } = useTranslation();
  const { allowed } = request;
  const [stale, setStale] = useState<unknown>(null);
  const facts: [string, ReactNode][] = [
    [t("requests.place"), request.place],
    [t("requests.category"), request.category],
    [
      t("requests.raisedBy"),
      <PersonLink id={request.raised_by_user_id} name={request.raised_by} />,
    ],
    [t("requests.raised"), formatDateTime(request.created_at)],
    [
      t("requests.worker"),
      request.worker_name ? (
        <PersonLink id={request.worker_user_id} name={request.worker_name} />
      ) : (
        t("requests.noWorker")
      ),
    ],
    [t("requests.rating"), request.rating ? `${request.rating}/5` : null],
  ];
  const props = { request, societyId };
  // The step this request is waiting for is open; the rest wait to be asked for.
  const next =
    allowed.assign && !request.assigned_to_role_id
      ? "assign"
      : allowed.statuses.length > 0
        ? "status"
        : allowed.assign
          ? "assign"
          : allowed.reopen
            ? "reopen"
            : allowed.rate
              ? "rate"
              : "comment";
  return (
    <>
      <PageHead title={`#${request.number} ${request.title}`}>
        <RequestStatus request={request} />
        {request.priority === "urgent" && (
          <span className="chip urgent">{t("requests.urgent")}</span>
        )}
        {request.is_overdue && <span className="chip late">{t("requests.overdue")}</span>}
      </PageHead>
      <p className="hint">
        {t("requests.due", { at: formatDateTime(request.due_at) })}
        {request.expected_on &&
          `. ${t("requests.expected", { on: formatDate(request.expected_on) })}`}
      </p>
      <div className="request">
        <section className="panel facts">
          {request.description && <p className="description">{request.description}</p>}
          <dl>
            {facts.map(([label, value]) =>
              value ? (
                <div key={label}>
                  <dt>{label}</dt>
                  <dd>{value}</dd>
                </div>
              ) : null,
            )}
          </dl>
        </section>
        <StaleContext.Provider value={setStale}>
          <div className="steps">
            <FormError message={stale ? errorText(t, stale) : null} />
            {allowed.assign && <Assign {...props} open={next === "assign"} />}
            {allowed.statuses.length > 0 && <ChangeStatus {...props} open={next === "status"} />}
            {allowed.reopen && <Reopen {...props} open={next === "reopen"} />}
            {allowed.rate && <Rate {...props} open={next === "rate"} />}
            <Comment {...props} open={next === "comment"} />
          </div>
        </StaleContext.Provider>
        <section className="panel history">
          <h2>{t("requests.timeline")}</h2>
          <ol className="timeline">
            {request.timeline.map((item) => {
              // The app itself does some things, such as closing a finished request.
              const by =
                !item.by_user_id && item.by === "System" ? t("timeline.system") : item.by;
              return (
                <li key={item.id} className={item.is_internal ? "internal" : undefined}>
                  <p>
                    <strong>
                      <Trans
                        i18nKey={`timeline.${item.kind}`}
                        values={{
                          status: item.to_status ? t(`requestStatus.${item.to_status}`) : "",
                        }}
                        components={{
                          by: <PersonLink id={item.by_user_id} name={by} />,
                          worker: (
                            <PersonLink id={item.worker_user_id} name={item.worker_name ?? ""} />
                          ),
                        }}
                      />
                    </strong>{" "}
                    <span className="hint">{formatDateTime(item.at)}</span>
                  </p>
                  {item.is_internal && <span className="chip">{t("requests.internalTag")}</span>}
                  {item.note && <p className="description">{item.note}</p>}
                  <Photos photos={item.photos} />
                </li>
              );
            })}
          </ol>
        </section>
      </div>
    </>
  );
}

function Step({ title, open, children }: { title: string; open: boolean; children: ReactNode }) {
  return (
    <details className="panel step" open={open || undefined}>
      <summary>
        <h2>{title}</h2>
      </summary>
      {children}
    </details>
  );
}

type StepProps = Props & { open: boolean };

function Photos({ photos }: { photos: Schemas["PhotoLink"][] }) {
  const { t } = useTranslation();
  if (photos.length === 0) return null;
  return (
    <div className="photos">
      {photos.map((photo, i) => (
        <a key={photo.id} href={photo.url} target="_blank" rel="noreferrer">
          <img src={photo.url} alt={`${t("common.photo")} ${i + 1}`} loading="lazy" />
        </a>
      ))}
    </div>
  );
}

function Failure({ error }: { error: unknown }) {
  const { t } = useTranslation();
  return <FormError message={error && !isStale(error) ? errorText(t, error) : null} />;
}

const assignSchema = z.object({ role_id: required, note: z.string().max(4000) });

function Assign({ request, societyId, open }: StepProps) {
  const { t } = useTranslation();
  const workers = useQuery({
    queryKey: [societyId, "workers"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/workers", {
          params: { path: { society_id: societyId } },
        }),
      ),
  });
  const form = useForm({
    resolver: zodResolver(assignSchema),
    defaultValues: { role_id: "", note: "" },
  });
  const assign = useRequestAction(
    (values: z.infer<typeof assignSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/requests/{request_id}/assign", {
          params: { path: paths(societyId, request.id) },
          body: {
            version: request.version,
            role_id: values.role_id,
            note: textOrNull(values.note),
          },
        }),
      ),
    t("done.assigned"),
    () => form.reset(),
  );
  const title = request.assigned_to_role_id ? "requests.reassign" : "requests.assign";

  return (
    <Step title={t(title)} open={open}>
      <Loaded query={workers}>
        {(list) => {
          if (list.length === 0) return <p>{t("requests.noWorkers")}</p>;
          const skilled = list.filter((w) => w.category_ids.includes(request.category_id));
          const others = list.filter((w) => !w.category_ids.includes(request.category_id));
          return (
            <form onSubmit={form.handleSubmit((values) => assign.mutate(values))} noValidate>
              <Field
                label={t("requests.worker")}
                error={form.formState.errors.role_id?.message}
              >
                <select {...form.register("role_id")}>
                  <option value="">{t("requests.chooseWorker")}</option>
                  {(
                    [
                      ["requests.doesThis", skilled],
                      ["requests.others", others],
                    ] as const
                  ).map(([label, group]) =>
                    group.length ? (
                      <optgroup key={label} label={t(label)}>
                        {group.map((w) => (
                          <option key={w.role_id} value={w.role_id}>
                            {t("requests.workerOption", { name: w.name, count: w.open_jobs })}
                          </option>
                        ))}
                      </optgroup>
                    ) : null,
                  )}
                </select>
              </Field>
              <Field label={t("common.note")} hint={t("requests.noteSeen")}>
                <textarea rows={2} {...form.register("note")} />
              </Field>
              <Failure error={assign.error} />
              <SubmitButton busy={assign.isPending}>{t(title)}</SubmitButton>
            </form>
          );
        }}
      </Loaded>
    </Step>
  );
}

const statusSchema = z
  .object({
    status: required,
    waiting_for: z.string(),
    expected_on: z.string(),
    note: z.string().max(4000),
    photos: z.custom<FileList>().optional(),
  })
  .refine((v) => v.status !== "waiting" || v.waiting_for !== "", {
    path: ["waiting_for"],
    message: "errors.required",
  });

function ChangeStatus({ request, societyId, open }: StepProps) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(statusSchema),
    defaultValues: { status: "", waiting_for: "", expected_on: "", note: "" },
  });
  const status = useWatch({ control: form.control, name: "status" });
  const change = useRequestAction(async (values: z.infer<typeof statusSchema>) => {
    const waiting = values.status === "waiting";
    return call(
      api.POST("/api/societies/{society_id}/requests/{request_id}/status", {
        params: { path: paths(societyId, request.id) },
        body: {
          version: request.version,
          status: values.status as Schemas["StatusIn"]["status"],
          waiting_for: waiting
            ? (values.waiting_for as Schemas["StatusIn"]["waiting_for"])
            : null,
          expected_on: waiting ? values.expected_on || null : null,
          note: textOrNull(values.note),
          photo_ids: await uploadPhotos(societyId, values.photos),
        },
      }),
    );
  }, t("done.status"), () => form.reset());
  const errors = form.formState.errors;
  return (
    <Step title={t("requests.changeStatus")} open={open}>
      <form onSubmit={form.handleSubmit((values) => change.mutate(values))} noValidate>
        <Field label={t("requests.newStatus")} error={errors.status?.message}>
          <select {...form.register("status")}>
            <option value="">{t("common.choose")}</option>
            {request.allowed.statuses.map((value) => (
              <option key={value} value={value}>
                {t(`requestStatus.${value}`)}
              </option>
            ))}
          </select>
        </Field>
        {status === "waiting" && (
          <>
            <Field label={t("requests.waitingFor")} error={errors.waiting_for?.message}>
              <select {...form.register("waiting_for")}>
                <option value="">{t("common.choose")}</option>
                {(["part", "resident", "vendor", "approval"] as const).map((value) => (
                  <option key={value} value={value}>
                    {t(`waitingFor.${value}`)}
                  </option>
                ))}
              </select>
            </Field>
            <Field label={t("requests.expectedOn")} hint={t("common.optional")}>
              <input type="date" {...form.register("expected_on")} />
            </Field>
          </>
        )}
        {status === "cancelled" && <p className="alert">{t("requests.cancelWarning")}</p>}
        <Field label={t("common.note")} hint={t("requests.noteSeen")}>
          <textarea rows={2} {...form.register("note")} />
        </Field>
        <Field label={t("common.addPhotos")}>
          <input type="file" accept="image/jpeg,image/png,image/webp" multiple {...form.register("photos")} />
        </Field>
        <Failure error={change.error} />
        <SubmitButton busy={change.isPending} danger={status === "cancelled"}>
          {t("requests.changeStatus")}
        </SubmitButton>
      </form>
    </Step>
  );
}

const reopenSchema = z.object({ note: required.max(4000) });

function Reopen({ request, societyId, open }: StepProps) {
  const { t } = useTranslation();
  const form = useForm({ resolver: zodResolver(reopenSchema), defaultValues: { note: "" } });
  const reopen = useRequestAction((values: z.infer<typeof reopenSchema>) =>
    call(
      api.POST("/api/societies/{society_id}/requests/{request_id}/reopen", {
        params: { path: paths(societyId, request.id) },
        body: { version: request.version, note: values.note },
      }),
    ),
    t("done.reopened"),
  );
  return (
    <Step title={t("requests.reopen")} open={open}>
      <form onSubmit={form.handleSubmit((values) => reopen.mutate(values))} noValidate>
        <Field label={t("requests.reopenWhy")} error={form.formState.errors.note?.message}>
          <textarea rows={2} {...form.register("note")} />
        </Field>
        <Failure error={reopen.error} />
        <SubmitButton busy={reopen.isPending}>{t("requests.reopen")}</SubmitButton>
      </form>
    </Step>
  );
}

function Rate({ request, societyId, open }: StepProps) {
  const { t } = useTranslation();
  const rate = useRequestAction((rating: number) =>
    call(
      api.PUT("/api/societies/{society_id}/requests/{request_id}/rating", {
        params: { path: paths(societyId, request.id) },
        body: { rating },
      }),
    ),
    t("done.rated"),
  );
  return (
    <Step title={t("requests.rate")} open={open}>
      <div className="actions" role="group" aria-label={t("requests.rate")}>
        {[1, 2, 3, 4, 5].map((value) => (
          <button
            key={value}
            type="button"
            className="toggle"
            aria-pressed={request.rating === value}
            disabled={rate.isPending}
            onClick={() => rate.mutate(value)}
          >
            {value}
          </button>
        ))}
      </div>
      <Failure error={rate.error} />
    </Step>
  );
}

const commentSchema = z.object({
  note: required.max(4000),
  is_internal: z.boolean(),
  photos: z.custom<FileList>().optional(),
});

function Comment({ request, societyId, open }: StepProps) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(commentSchema),
    defaultValues: { note: "", is_internal: false },
  });
  const comment = useRequestAction(
    async (values: z.infer<typeof commentSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/requests/{request_id}/comments", {
          params: { path: paths(societyId, request.id) },
          body: {
            note: values.note,
            is_internal: request.allowed.comment_internally && values.is_internal,
            photo_ids: await uploadPhotos(societyId, values.photos),
          },
        }),
      ),
    t("done.commented"),
    () => form.reset(),
  );
  const officeOnly = useWatch({ control: form.control, name: "is_internal" });
  return (
    <Step title={t("requests.comment")} open={open}>
      <form onSubmit={form.handleSubmit((values) => comment.mutate(values))} noValidate>
        <Field
          label={t("common.note")}
          hint={t(
            request.allowed.comment_internally && officeOnly
              ? "requests.commentOffice"
              : "requests.commentSeen",
          )}
          error={form.formState.errors.note?.message}
        >
          <textarea rows={3} {...form.register("note")} />
        </Field>
        {request.allowed.comment_internally && (
          <Check label={t("requests.internal")} {...form.register("is_internal")} />
        )}
        <Field label={t("common.addPhotos")}>
          <input type="file" accept="image/jpeg,image/png,image/webp" multiple {...form.register("photos")} />
        </Field>
        <Failure error={comment.error} />
        <SubmitButton busy={comment.isPending}>{t("requests.comment")}</SubmitButton>
      </form>
    </Step>
  );
}
