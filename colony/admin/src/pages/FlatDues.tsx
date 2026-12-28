import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { Link, useParams } from "@tanstack/react-router";
import { useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { BackLink } from "../ui/BackLink";
import { Dialog, Empty, Loaded, PageHead } from "../ui/components";
import { formatDate, formatMonth, localDate } from "../ui/format";
import { Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { positiveMoney, rupees, toPaise } from "../ui/money";
import { ReasonDialog } from "../ui/ReasonDialog";
import { required } from "../ui/schema";
import { PaymentTable } from "./PaymentTable";
import { RecordPayment } from "./RecordPayment";

type Bill = Schemas["BillOut"];

export function FlatDues() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const { flatId = "" } = useParams({ strict: false });
  const query = useQuery({
    queryKey: [society.id, "dues", flatId],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/billing/flats/{flat_id}", {
          params: { path: { society_id: society.id, flat_id: flatId } },
        }),
      ),
  });
  return (
    <>
      <BackLink to="/p/$societyId/dues" params={{ societyId: society.id }}>
        {t("common.back")}
      </BackLink>
      <Loaded query={query}>{(data) => <View dues={data} />}</Loaded>
    </>
  );
}

function View({ dues }: { dues: Schemas["FlatDues"] }) {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const [open, setOpen] = useState<"pay" | "opening" | "month" | null>(null);
  const close = () => setOpen(null);
  const hasOpening = dues.bills.some((b) => b.kind === "opening_balance" && !b.cancelled_at);
  return (
    <>
      <PageHead title={`${t("common.flat")} ${dues.flat}`}>
        {access.can("money") && (
          <>
            {!hasOpening && (
              <button type="button" onClick={() => setOpen("opening")}>
                {t("money.addOpening")}
              </button>
            )}
            <button type="button" onClick={() => setOpen("month")}>
              {t("money.issueOne")}
            </button>
            <button type="button" className="primary" onClick={() => setOpen("pay")}>
              {t("money.record")}
            </button>
          </>
        )}
        {access.can("see_people") && (
          <Link
            to="/p/$societyId/flats/$flatId"
            params={{ societyId: society.id, flatId: dues.flat_id }}
          >
            {t("money.seeFlat")}
          </Link>
        )}
      </PageHead>
      <p>
        <strong>{t("money.dueNow", { amount: rupees(dues.due_paise) })}</strong>{" "}
        {dues.credit_paise > 0 && t("money.credit", { amount: rupees(dues.credit_paise) })}
      </p>
      <section className="panel">
        <h2>{t("nav.bills")}</h2>
        {dues.bills.length === 0 && <Empty>{t("money.noBills")}</Empty>}
        {dues.bills.map((bill) => (
          <BillItem key={bill.id} bill={bill} />
        ))}
      </section>
      <section className="panel">
        <h2>{t("nav.payments")}</h2>
        {dues.payments.length === 0 ? (
          <Empty>{t("money.noPayments")}</Empty>
        ) : (
          <PaymentTable payments={dues.payments} />
        )}
      </section>
      {open === "pay" && <RecordPayment flatId={dues.flat_id} onClose={close} />}
      {open === "opening" && <Opening flatId={dues.flat_id} onClose={close} />}
      {open === "month" && <IssueOne dues={dues} onClose={close} />}
    </>
  );
}

const chargeNames = (bill: Bill) =>
  bill.lines
    .filter((line) => line.kind === "charge")
    .map((line) => line.label)
    .join(", ");

function BillItem({ bill }: { bill: Bill }) {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const [cancelling, setCancelling] = useState(false);
  const paid = bill.paid_paise >= bill.total_paise;
  return (
    <details className={bill.cancelled_at ? "bill struck" : "bill"}>
      <summary>
        <span>
          {bill.month ? formatMonth(bill.month) : t("money.opening")}
          {bill.month && <span className="sub">{chargeNames(bill)}</span>}
        </span>
        <span className="chips">
          {bill.is_overdue && <span className="chip late">{t("money.overdue")}</span>}
          {!bill.cancelled_at && !paid && bill.paid_paise > 0 && (
            <span className="chip flag">
              {t("money.left", { amount: rupees(bill.total_paise - bill.paid_paise) })}
            </span>
          )}
          {!bill.cancelled_at && paid && (
            <span className="chip status-done">{t("money.paid")}</span>
          )}
          <strong className="amount">{rupees(bill.total_paise)}</strong>
        </span>
      </summary>
      <p className="hint">
        {t("money.billMeta", {
          number: bill.number,
          name: bill.billed_to,
          issued: formatDate(bill.issued_on),
          due: formatDate(bill.due_on),
        })}
      </p>
      {bill.cancelled_at && <p>{t("money.cancelled", { why: bill.cancel_reason })}</p>}
      <BillLines lines={bill.lines} />
      {bill.payments.map((payment) => (
        <span key={payment.payment_id} className="sub">
          {t("money.receiptPart", {
            number: payment.receipt_number,
            amount: rupees(payment.amount_paise),
          })}
        </span>
      ))}
      {!bill.cancelled_at && bill.paid_paise > 0 && !paid && (
        <p>{t("money.partPaid", { amount: rupees(bill.paid_paise) })}</p>
      )}
      {!bill.cancelled_at && access.can("money") && (
        <button type="button" onClick={() => setCancelling(true)}>
          {t("money.cancelBill")}
        </button>
      )}
      {cancelling && (
        <ReasonDialog
          title={t("money.cancelBillTitle", { number: bill.number })}
          body={t("money.cancelBillBody")}
          submit={t("money.cancelBill")}
          said={t("done.billCancelled")}
          onSubmit={(reason) =>
            call(
              api.POST("/api/societies/{society_id}/billing/bills/{bill_id}/cancel", {
                params: { path: { society_id: society.id, bill_id: bill.id } },
                body: { reason },
              }),
            )
          }
          onClose={() => setCancelling(false)}
        />
      )}
    </details>
  );
}

export function BillLines({ lines }: { lines: Schemas["LineOut"][] }) {
  const { t } = useTranslation();
  return (
    <ul className="rows">
      {lines.map((line, index) => (
        <li key={index}>
          <span>
            {line.kind === "late_fee"
              ? t("money.lateFeeFor", { bill: line.label })
              : line.kind === "opening_balance"
                ? t("money.opening")
                : line.label}
            {line.quantity > 1 && (
              <span className="sub">
                {t("money.perSqftLine", { area: line.quantity, rate: rupees(line.rate_paise) })}
              </span>
            )}
          </span>
          <span className="amount">{rupees(line.amount_paise)}</span>
        </li>
      ))}
    </ul>
  );
}

const openingSchema = z.object({ amount: positiveMoney, due_on: required });

function Opening({ flatId, onClose }: { flatId: string; onClose: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const form = useForm({
    resolver: zodResolver(openingSchema),
    defaultValues: { amount: "", due_on: localDate() },
  });
  const errors = form.formState.errors;
  const save = useAction(
    (values: z.infer<typeof openingSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/billing/flats/{flat_id}/opening-balance", {
          params: { path: { society_id: society.id, flat_id: flatId } },
          body: { amount_paise: toPaise(values.amount), due_on: values.due_on },
        }),
      ),
    onClose,
    t("done.openingAdded"),
  );
  return (
    <Dialog title={t("money.addOpening")} onClose={onClose}>
      <p>{t("money.openingBody")}</p>
      <ActionForm
        onSubmit={form.handleSubmit((values) => save.mutate(values))}
        action={save}
        submit={t("common.save")}
      >
        <Field label={t("money.amount")} error={errors.amount?.message}>
          <input inputMode="decimal" {...form.register("amount")} />
        </Field>
        <Field label={t("money.wasDue")} error={errors.due_on?.message}>
          <input type="date" {...form.register("due_on")} />
        </Field>
      </ActionForm>
    </Dialog>
  );
}

const monthSchema = z.object({ run_id: required });

/** For a flat that was cancelled or added late in a month already published. */
function IssueOne({ dues, onClose }: { dues: Schemas["FlatDues"]; onClose: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const path = { society_id: society.id };
  const months = useQuery({
    queryKey: [society.id, "months"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/billing/months", { params: { path } })),
  });
  // A month can have several sets of bills, for different charges.
  const live = dues.bills.filter((b) => !b.cancelled_at);
  const free = months.data?.filter(
    (m) =>
      !live.some(
        (b) =>
          b.month === m.month &&
          b.lines.some((line) => line.kind === "charge" && m.charges.includes(line.label)),
      ),
  );
  const form = useForm({ resolver: zodResolver(monthSchema), defaultValues: { run_id: "" } });
  const save = useAction(
    (values: z.infer<typeof monthSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/billing/months/{run_id}/bills", {
          params: { path: { ...path, run_id: values.run_id } },
          body: { flat_id: dues.flat_id },
        }),
      ),
    onClose,
    t("done.billIssued"),
  );
  return (
    <Dialog title={t("money.issueOne")} onClose={onClose}>
      <p>{t("money.issueOneBody")}</p>
      {free?.length === 0 ? (
        <Empty>{t("money.nothingToIssue")}</Empty>
      ) : (
        <ActionForm
          onSubmit={form.handleSubmit((values) => save.mutate(values))}
          action={save}
          submit={t("money.issue")}
        >
          <Field label={t("money.month")} error={form.formState.errors.run_id?.message}>
            <select {...form.register("run_id")}>
              <option value="">{t("common.choose")}</option>
              {free?.map((m) => (
                <option key={m.id} value={m.id}>
                  {`${formatMonth(m.month)}: ${m.charges.join(", ")}`}
                </option>
              ))}
            </select>
          </Field>
        </ActionForm>
      )}
    </Dialog>
  );
}
