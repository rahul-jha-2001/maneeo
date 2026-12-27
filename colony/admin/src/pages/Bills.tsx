import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Confirm, Empty, Loaded, PageHead } from "../ui/components";
import { formatDate, formatMonth, localDate } from "../ui/format";
import { Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { rupees } from "../ui/money";
import { required } from "../ui/schema";
import { BillLines } from "./FlatDues";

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
        {access.canEditMoney && !making && (
          <button type="button" className="primary" onClick={() => setMaking(true)}>
            {t("money.makeBills")}
          </button>
        )}
      </PageHead>
      <Loaded query={months}>
        {(list) => (
          <>
            {making && <MakeBills done={list} onClose={() => setMaking(false)} />}
            {list.length === 0 && !making && <Empty>{t("money.noMonths")}</Empty>}
            {list.length > 0 && <Months list={list} />}
          </>
        )}
      </Loaded>
    </>
  );
}

function Months({ list }: { list: Month[] }) {
  const { t } = useTranslation();
  return (
    <table>
      <thead>
        <tr>
          <th>{t("money.month")}</th>
          <th>{t("money.dueOn")}</th>
          <th className="money">{t("money.billCount")}</th>
          <th className="money">{t("money.billed")}</th>
          <th className="money">{t("money.paid")}</th>
        </tr>
      </thead>
      <tbody>
        {list.map((m) => (
          <tr key={m.id}>
            <td data-label={t("money.month")}>{formatMonth(m.month)}</td>
            <td data-label={t("money.dueOn")}>{formatDate(m.due_on)}</td>
            <td data-label={t("money.billCount")} className="money">
              {m.bills}
            </td>
            <td data-label={t("money.billed")} className="money">
              {rupees(m.total_paise)}
            </td>
            <td data-label={t("money.paid")} className="money">
              {rupees(m.paid_paise)}
            </td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}

const schema = z.object({ month: required, due_on: required });
type Values = z.infer<typeof schema>;

/** The last three months to three ahead, as first days. */
function monthChoices(): string[] {
  const [year = 0, month = 1] = localDate().split("-").map(Number);
  return [-3, -2, -1, 0, 1, 2, 3].map((n) =>
    new Date(Date.UTC(year, month - 1 + n, 1)).toISOString().slice(0, 10),
  );
}

/** Look first, then publish: once published, residents are told and a bill cannot be edited. */
function MakeBills({ done, onClose }: { done: Month[]; onClose: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const path = { society_id: society.id };
  const [asked, setAsked] = useState<Values | null>(null);
  const taken = new Set(done.map((m) => m.month));
  const free = monthChoices().filter((m) => !taken.has(m));
  const thisMonth = `${localDate().slice(0, 7)}-01`;
  const form = useForm<Values>({
    resolver: zodResolver(schema),
    defaultValues: {
      month: free.find((m) => m >= thisMonth) ?? "",
      due_on: localDate(-10),
    },
  });
  const preview = useAction(
    (values: Values) =>
      call(
        api.POST("/api/societies/{society_id}/billing/months/preview", {
          params: { path },
          body: values,
        }),
      ),
  );
  const errors = form.formState.errors;
  return (
    <section className="panel">
      <header className="panel-head">
        <h2>{t("money.makeBills")}</h2>
        <button type="button" className="link" onClick={onClose}>
          {t("common.close")}
        </button>
      </header>
      <ActionForm
        onSubmit={form.handleSubmit((values) => {
          setAsked(values);
          preview.mutate(values);
        })}
        action={preview}
        submit={t("money.preview")}
      >
        <div className="filters">
          <Field label={t("money.month")} error={errors.month?.message}>
            <select {...form.register("month", { onChange: () => preview.reset() })}>
              <option value="">{t("common.choose")}</option>
              {free.map((m) => (
                <option key={m} value={m}>
                  {formatMonth(m)}
                </option>
              ))}
            </select>
          </Field>
          <Field label={t("money.dueOn")} error={errors.due_on?.message}>
            <input
              type="date"
              min={localDate()}
              {...form.register("due_on", { onChange: () => preview.reset() })}
            />
          </Field>
        </div>
      </ActionForm>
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
  asked: Values;
  onDone: () => void;
}) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const [confirming, setConfirming] = useState(false);
  const publish = useAction(
    () =>
      call(
        api.POST("/api/societies/{society_id}/billing/months", {
          params: { path: { society_id: society.id } },
          body: { ...asked, expected_total_paise: data.total_paise },
        }),
      ),
    onDone,
  );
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
      <h3>{summary}</h3>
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
          {t("money.publish")}
        </button>
      )}
      {confirming && (
        <Confirm
          title={t("money.publishTitle", { month: formatMonth(asked.month) })}
          body={`${summary} ${t("money.publishBody")}`}
          action={t("money.publish")}
          busy={publish.isPending}
          error={publish.error}
          onConfirm={() => publish.mutate(undefined)}
          onClose={() => setConfirming(false)}
        />
      )}
    </>
  );
}
