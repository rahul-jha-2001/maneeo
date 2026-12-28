import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useEffect, useRef, useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Confirm, Empty, Loaded, PageHead, Table } from "../ui/components";
import { formatDate, formatMonth, localDate } from "../ui/format";
import { Check, Field, FormError } from "../ui/form";
import { useAction } from "../ui/hooks";
import { rupees } from "../ui/money";
import { required } from "../ui/schema";
import { RunFlats, ScheduleFlats } from "./BillFlats";
import { BillLines } from "./FlatDues";
import { basisLine } from "./Charges";
import { type Audience, EVERYONE, FlatPicker, hasChoice } from "./FlatPicker";

type Month = Schemas["RunOut"];

export function Bills() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const [making, setMaking] = useState(false);
  const months = useQuery({
    queryKey: [society.id, "months"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/billing/months", {
          params: { path: { society_id: society.id } },
        }),
      ),
  });
  return (
    <>
      <PageHead title={t("nav.bills")}>
        {access.can("money") && !making && (
          <button type="button" className="primary" onClick={() => setMaking(true)}>
            {t("money.createBill")}
          </button>
        )}
      </PageHead>
      {making && <CreateBill onClose={() => setMaking(false)} />}
      <Monthly />
      <Loaded query={months}>
        {(list) =>
          list.length > 0 ? <Months list={list} /> : making ? null : <Empty>{t("money.noMonths")}</Empty>
        }
      </Loaded>
    </>
  );
}

/** The bills that go out by themselves. */
function Monthly() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const path = { society_id: society.id };
  const [editing, setEditing] = useState<Schemas["ScheduleOut"] | null>(null);
  const [stopping, setStopping] = useState<Schemas["ScheduleOut"] | null>(null);
  const query = useQuery({
    queryKey: [society.id, "schedules"],
    queryFn: () =>
      call(api.GET("/api/societies/{society_id}/billing/schedules", { params: { path } })),
  });
  const stop = useAction(
    (id: string) =>
      call(
        api.POST("/api/societies/{society_id}/billing/schedules/{schedule_id}/stop", {
          params: { path: { ...path, schedule_id: id } },
        }),
      ),
    () => setStopping(null),
    t("done.monthlyStopped"),
  );
  return (
    <Loaded query={query}>
      {(list) =>
        list.length === 0 ? null : (
          <section className="panel">
            <h2>{t("money.everyMonth")}</h2>
            <ul className="rows">
              {list.map((s) => (
                <li key={s.id}>
                  <span>
                    <strong>{s.charges.join(", ")}</strong>
                    <span className="sub">
                      {t("money.monthlyLine", {
                        on: formatDate(s.next_issue_on),
                        day: s.due_day,
                        amount: rupees(s.total_paise),
                      })}
                    </span>
                    <span className="sub">{t("money.flatsBilled", { count: s.bills })}</span>
                    {s.problems
                      .filter((p) => p.code === "no_area")
                      .map((p) => (
                        <span key={`${p.flat_id}-${p.charge}`} className="sub">
                          {t("money.noArea", { flat: p.flat, charge: p.charge })}
                        </span>
                      ))}
                  </span>
                  {access.can("money") && (
                    <span className="actions">
                      <button
                        type="button"
                        aria-label={`${t("money.changeFlats")}: ${s.charges.join(", ")}`}
                        onClick={() => setEditing(s)}
                      >
                        {t("money.changeFlats")}
                      </button>
                      <button
                        type="button"
                        aria-label={`${t("money.stop")}: ${s.charges.join(", ")}`}
                        onClick={() => setStopping(s)}
                      >
                        {t("money.stop")}
                      </button>
                    </span>
                  )}
                </li>
              ))}
            </ul>
            {editing && <ScheduleFlats schedule={editing} onClose={() => setEditing(null)} />}
            {stopping && (
              <Confirm
                title={t("money.stopTitle", { name: stopping.charges.join(", ") })}
                body={t("money.stopBody")}
                action={t("money.stop")}
                busy={stop.isPending}
                error={stop.error}
                onConfirm={() => stop.mutate(stopping.id)}
                onClose={() => setStopping(null)}
              />
            )}
          </section>
        )
      }
    </Loaded>
  );
}

function Months({ list }: { list: Month[] }) {
  const { t } = useTranslation();
  const [open, setOpen] = useState<Month | null>(null);
  return (
    <>
      {open && <RunFlats run={open} onClose={() => setOpen(null)} />}
      <Table>
        <thead>
          <tr role="row">
            <th role="columnheader">{t("money.month")}</th>
            <th role="columnheader">{t("nav.charges")}</th>
            <th role="columnheader">{t("money.dueOn")}</th>
            <th role="columnheader" className="money">{t("nav.flats")}</th>
            <th role="columnheader" className="money">{t("money.billed")}</th>
            <th role="columnheader" className="money">{t("money.paid")}</th>
          </tr>
        </thead>
        <tbody>
          {list.map((m) => (
            <tr role="row" key={m.id}>
              <td role="cell" data-label={t("money.month")}>{formatMonth(m.month)}</td>
              <td role="cell" data-label={t("nav.charges")}>
                {m.charges.join(", ")}
                <span className="sub">{t(m.is_recurring ? "money.monthly" : "money.once")}</span>
              </td>
              <td role="cell" data-label={t("money.dueOn")}>{formatDate(m.due_on)}</td>
              <td role="cell" data-label={t("nav.flats")} className="money">
                <button
                  type="button"
                  className="link"
                  aria-label={`${t("money.flatsView", { count: m.bills })}. ${t("money.flatsOf", {
                    month: formatMonth(m.month),
                  })}`}
                  onClick={() => setOpen(m)}
                >
                  {t("money.flatsView", { count: m.bills })}
                </button>
              </td>
              <td role="cell" data-label={t("money.billed")} className="money">
                {rupees(m.total_paise)}
              </td>
              <td role="cell" data-label={t("money.paid")} className="money">
                {rupees(m.paid_paise)}
              </td>
            </tr>
          ))}
        </tbody>
      </Table>
    </>
  );
}

const schema = z
  .object({
    repeat: z.enum(["once", "monthly"]),
    charge_ids: z.array(z.string()).min(1, "money.pickCharge"),
    month: required,
    due_on: z.string(),
    issue_day: z.string(),
    due_day: z.string(),
  })
  .refine((v) => v.repeat === "monthly" || v.due_on !== "", {
    path: ["due_on"],
    message: "errors.required",
  })
  .refine((v) => v.repeat === "once" || Number(v.due_day) >= Number(v.issue_day), {
    path: ["due_day"],
    message: "money.dueBeforeIssue",
  });
type Values = z.infer<typeof schema>;
type Asked =
  | { repeat: "once"; body: Schemas["RunIn"] }
  | { repeat: "monthly"; body: Schemas["ScheduleIn"] };

const DAYS = Array.from({ length: 28 }, (_, i) => String(i + 1));

/** Months around this one, as first days. */
function monthChoices(from: number): string[] {
  const [year = 0, month = 1] = localDate().split("-").map(Number);
  return Array.from({ length: 4 - from }, (_, i) =>
    new Date(Date.UTC(year, month - 1 + from + i, 1)).toISOString().slice(0, 10),
  );
}

function asRequest(v: Values, who: Audience): Asked {
  const { charge_ids, month } = v;
  return v.repeat === "once"
    ? { repeat: "once", body: { charge_ids, who, month, due_on: v.due_on } }
    : {
        repeat: "monthly",
        body: {
          charge_ids,
          who,
          first_month: month,
          issue_day: Number(v.issue_day),
          due_day: Number(v.due_day),
        },
      };
}

/** Look first, then publish: once published, residents are told and a bill cannot be edited. */
function CreateBill({ onClose }: { onClose: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const path = { society_id: society.id };
  const [asked, setAsked] = useState<Asked | null>(null);
  const [who, setWho] = useState(EVERYONE);
  const [noFlats, setNoFlats] = useState(false);
  const charges = useQuery({
    queryKey: [society.id, "charges"],
    queryFn: () =>
      call(api.GET("/api/societies/{society_id}/billing/charges", { params: { path } })),
  });
  const form = useForm<Values>({
    resolver: zodResolver(schema),
    defaultValues: {
      repeat: "once",
      charge_ids: [],
      month: `${localDate().slice(0, 7)}-01`,
      due_on: localDate(-10),
      issue_day: "1",
      due_day: "10",
    },
  });
  const repeat = useWatch({ control: form.control, name: "repeat" });
  const preview = useAction(({ repeat, body }: Asked) =>
    repeat === "once"
      ? call(
          api.POST("/api/societies/{society_id}/billing/months/preview", {
            params: { path },
            body,
          }),
        )
      : call(
          api.POST("/api/societies/{society_id}/billing/schedules/preview", {
            params: { path },
            body,
          }),
        ),
  );
  const errors = form.formState.errors;
  // What was looked at no longer matches the form.
  const changed = { onChange: () => preview.reset() };
  const day = (name: "issue_day" | "due_day") => (
    <Field label={t(name === "issue_day" ? "money.issueDay" : "money.dueDay")} error={errors[name]?.message}>
      <select {...form.register(name, changed)}>
        {DAYS.map((d) => (
          <option key={d}>{d}</option>
        ))}
      </select>
    </Field>
  );
  return (
    <section className="panel">
      <header className="panel-head">
        <h2>{t("money.createBill")}</h2>
        <button type="button" className="link" onClick={onClose}>
          {t("common.close")}
        </button>
      </header>
      <Loaded query={charges}>
        {(list) => {
          const active = list.filter((c) => c.is_active);
          if (active.length === 0) return <Empty>{t("money.chargesFirst")}</Empty>;
          return (
            <ActionForm
              onSubmit={form.handleSubmit((values) => {
                setNoFlats(!hasChoice(who));
                if (!hasChoice(who)) return;
                const next = asRequest(values, who);
                setAsked(next);
                preview.mutate(next);
              })}
              action={preview}
              submit={t("money.preview")}
              busyText={t("common.loading")}
            >
              <fieldset className="choices">
                <legend>{t("money.whichCharges")}</legend>
                {active.map((c) => (
                  <Check
                    key={c.id}
                    label={`${c.name} (${basisLine(t, c)})`}
                    value={c.id}
                    {...form.register("charge_ids", changed)}
                  />
                ))}
                <FormError message={errors.charge_ids?.message ? t("money.pickCharge") : null} />
              </fieldset>
              <FlatPicker
                who={who}
                onChange={(next) => {
                  setWho(next);
                  setNoFlats(false);
                  preview.reset();
                }}
              />
              <FormError message={noFlats ? t("money.pickFlats") : null} />
              <div className="filters">
                <Field label={t("money.howOften")}>
                  <select
                    {...form.register("repeat", {
                      onChange: () => {
                        preview.reset();
                        form.setValue("month", `${localDate().slice(0, 7)}-01`);
                      },
                    })}
                  >
                    <option value="once">{t("money.once")}</option>
                    <option value="monthly">{t("money.monthly")}</option>
                  </select>
                </Field>
                <Field
                  label={t(repeat === "once" ? "money.forMonth" : "money.firstMonth")}
                  error={errors.month?.message}
                >
                  <select {...form.register("month", changed)}>
                    {monthChoices(repeat === "once" ? -3 : 0).map((m) => (
                      <option key={m} value={m}>
                        {formatMonth(m)}
                      </option>
                    ))}
                  </select>
                </Field>
                {repeat === "once" ? (
                  <Field label={t("money.dueOn")} error={errors.due_on?.message}>
                    <input type="date" min={localDate()} {...form.register("due_on", changed)} />
                  </Field>
                ) : (
                  <>
                    {day("issue_day")}
                    {day("due_day")}
                  </>
                )}
              </div>
              {repeat === "monthly" && <p className="hint">{t("money.monthlyHint")}</p>}
            </ActionForm>
          );
        }}
      </Loaded>
      {preview.data && asked && <Preview data={preview.data} asked={asked} onDone={onClose} />}
    </section>
  );
}

function Preview({
  data,
  asked,
  onDone,
}: {
  data: Schemas["RunPreview"];
  asked: Asked;
  onDone: () => void;
}) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const [confirming, setConfirming] = useState(false);
  const heading = useRef<HTMLHeadingElement>(null);
  // It opens below the form, out of sight on a small screen.
  useEffect(() => {
    heading.current?.focus({ preventScroll: true });
    heading.current?.scrollIntoView?.({ block: "start" });
  }, [data]);
  const params = { path: { society_id: society.id } };
  const expected_total_paise = data.total_paise;
  const publish = useAction(async () => {
    if (asked.repeat === "once") {
      const body = { ...asked.body, expected_total_paise };
      await call(api.POST("/api/societies/{society_id}/billing/months", { params, body }));
    } else {
      const body = { ...asked.body, expected_total_paise };
      await call(api.POST("/api/societies/{society_id}/billing/schedules", { params, body }));
    }
  }, onDone, asked.repeat === "once"
    ? t("done.billsPublished", { count: data.bills.length })
    : t("done.monthlyStarted"));
  const once = asked.repeat === "once";
  const firstDay = once
    ? ""
    : `${asked.body.first_month.slice(0, 8)}${String(asked.body.issue_day).padStart(2, "0")}`;
  const goesNow = once || firstDay <= localDate();
  const action = t(once ? "money.publish" : "money.startMonthly");
  const stopped = data.problems.some((p) => p.code === "no_area");
  const summary = t("money.previewTotal", {
    count: data.bills.length,
    amount: rupees(data.total_paise),
  });
  return (
    <>
      {data.problems.length > 0 && (
        <div className={stopped ? "alert" : "notice"} role={stopped ? "alert" : undefined}>
          <ul>
            {data.problems.map((p, index) => (
              <li key={index}>
                {p.code === "no_area"
                  ? t("money.noArea", { flat: p.flat, charge: p.charge })
                  : t("money.noCharges", { flat: p.flat })}
              </li>
            ))}
          </ul>
        </div>
      )}
      <h3 ref={heading} tabIndex={-1}>
        {summary}
      </h3>
      {data.bills.map((bill) => (
        <details key={bill.flat_id} className="bill">
          <summary>
            <span>
              {bill.flat} <span className="hint">{bill.billed_to}</span>
            </span>
            <strong className="amount">{rupees(bill.total_paise)}</strong>
          </summary>
          <BillLines lines={bill.lines} />
        </details>
      ))}
      {data.bills.length > 0 && !stopped && (
        <button type="button" className="primary" onClick={() => setConfirming(true)}>
          {action}
        </button>
      )}
      {confirming && (
        <Confirm
          title={
            once
              ? t("money.publishTitle", { month: formatMonth(asked.body.month) })
              : t("money.startTitle")
          }
          body={`${summary} ${
            goesNow
              ? t("money.publishBody")
              : t("money.startBody", { on: formatDate(firstDay) })
          }`}
          action={action}
          tone="primary"
          busy={publish.isPending}
          error={publish.error}
          onConfirm={() => publish.mutate(undefined)}
          onClose={() => setConfirming(false)}
        />
      )}
    </>
  );
}
