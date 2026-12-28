import { Link } from "@tanstack/react-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionsHeading, Table } from "../ui/components";
import { formatDate } from "../ui/format";
import { rupees } from "../ui/money";
import { ReasonDialog } from "../ui/ReasonDialog";

type Payment = Schemas["PaymentOut"];

export function PaymentTable({ payments, showFlat }: { payments: Payment[]; showFlat?: boolean }) {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const [undoing, setUndoing] = useState<Payment | null>(null);
  return (
    <>
      <Table>
        <thead>
          <tr role="row">
            <th role="columnheader">{t("money.receipt")}</th>
            <th role="columnheader">{t("money.receivedOn")}</th>
            {showFlat && <th role="columnheader">{t("common.flat")}</th>}
            <th role="columnheader">{t("money.how")}</th>
            <th role="columnheader" className="money">{t("money.amount")}</th>
            <th role="columnheader">{t("money.recordedBy")}</th>
            <ActionsHeading />
          </tr>
        </thead>
        <tbody>
          {payments.map((p) => (
            <tr role="row" key={p.id} className={p.reversed_at ? "struck" : undefined}>
              <td role="cell" data-label={t("money.receipt")}>{p.receipt_number}</td>
              <td role="cell" data-label={t("money.receivedOn")}>{formatDate(p.received_on)}</td>
              {showFlat && (
                <td role="cell" data-label={t("common.flat")}>
                  <Link
                    to="/p/$societyId/dues/$flatId"
                    params={{ societyId: society.id, flatId: p.flat_id }}
                    className="nowrap"
                  >
                    {p.flat}
                  </Link>
                </td>
              )}
              <td role="cell" data-label={t("money.how")}>
                <span>{t(`method.${p.method}`)}</span>
                {p.reference && <span className="sub">{p.reference}</span>}
              </td>
              <td role="cell" data-label={t("money.amount")} className="money">
                <span className="amount">{rupees(p.amount_paise)}</span>
                {p.bills.map((bill) => (
                  <span key={bill.bill_id} className="sub">
                    {t("money.billPart", { number: bill.number, amount: rupees(bill.amount_paise) })}
                  </span>
                ))}
              </td>
              <td role="cell" data-label={t("money.recordedBy")}>{p.recorded_by}</td>
              <td role="cell" className="actions">
                {p.reversed_at ? (
                  <span className="sub">{t("money.cancelled", { why: p.reversal_reason })}</span>
                ) : access.can("money") ? (
                  <button
                    type="button"
                    aria-label={`${t("money.wrongEntry")}: ${t("money.receipt")} ${p.receipt_number}`}
                    onClick={() => setUndoing(p)}
                  >
                    {t("money.wrongEntry")}
                  </button>
                ) : null}
              </td>
            </tr>
          ))}
        </tbody>
      </Table>
      {undoing && (
        <ReasonDialog
          title={t("money.undoTitle", { number: undoing.receipt_number })}
          body={t("money.undoBody")}
          submit={t("money.undo")}
          said={t("done.paymentCancelled")}
          onSubmit={(reason) =>
            call(
              api.POST("/api/societies/{society_id}/billing/payments/{payment_id}/reverse", {
                params: { path: { society_id: society.id, payment_id: undoing.id } },
                body: { reason },
              }),
            )
          }
          onClose={() => setUndoing(null)}
        />
      )}
    </>
  );
}
