import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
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
      <table>
        <thead>
          <tr>
            <th>{t("money.receipt")}</th>
            <th>{t("money.receivedOn")}</th>
            {showFlat && <th>{t("common.flat")}</th>}
            <th>{t("money.how")}</th>
            <th className="money">{t("money.amount")}</th>
            <th>{t("money.recordedBy")}</th>
            <th />
          </tr>
        </thead>
        <tbody>
          {payments.map((p) => (
            <tr key={p.id} className={p.reversed_at ? "struck" : undefined}>
              <td data-label={t("money.receipt")}>{p.receipt_number}</td>
              <td data-label={t("money.receivedOn")}>{formatDate(p.received_on)}</td>
              {showFlat && <td data-label={t("common.flat")}>{p.flat}</td>}
              <td data-label={t("money.how")}>
                <span>{t(`method.${p.method}`)}</span>
                {p.reference && <span className="sub">{p.reference}</span>}
              </td>
              <td data-label={t("money.amount")} className="money">
                <span className="amount">{rupees(p.amount_paise)}</span>
                {p.bills.map((bill) => (
                  <span key={bill.bill_id} className="sub">
                    {t("money.billPart", { number: bill.number, amount: rupees(bill.amount_paise) })}
                  </span>
                ))}
              </td>
              <td data-label={t("money.recordedBy")}>{p.recorded_by}</td>
              <td className="actions">
                {p.reversed_at ? (
                  <span className="sub">{t("money.cancelled", { why: p.reversal_reason })}</span>
                ) : access.can("money") ? (
                  <button type="button" onClick={() => setUndoing(p)}>
                    {t("money.wrongEntry")}
                  </button>
                ) : null}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
      {undoing && (
        <ReasonDialog
          title={t("money.undoTitle", { number: undoing.receipt_number })}
          body={t("money.undoBody")}
          submit={t("money.undo")}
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
