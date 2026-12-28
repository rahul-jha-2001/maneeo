import { useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import type { BillOut, FlatDues, PaymentOut } from "../../../api/types";
import { useGet } from "../../../features/api";
import { formatDate, formatMonth, rupees } from "../../../features/format";
import { Header } from "../../../features/TopBar";
import { Body, Card, Chip, Loadable, Muted, Row, Screen, Strong, Title } from "../../../ui";

export default function Dues() {
  const { t } = useTranslation();
  const { id, societyId } = useLocalSearchParams<{ id: string; societyId: string }>();
  const query = useGet<FlatDues>(`/api/societies/${societyId}/billing/flats/${id}`);
  const dues = query.data;
  // The oldest bill still open says by when to pay.
  const next = dues?.bills
    .filter((b) => !b.cancelled_at && b.paid_paise < b.total_paise)
    .sort((a, b) => a.due_on.localeCompare(b.due_on))[0];
  const tone = !dues?.due_paise ? "soft" : dues.bills.some((b) => b.is_overdue) ? "danger" : "warn";
  return (
    <Screen onRefresh={() => void query.refetch()}>
      <Header title={t("dues.title")} />
      <Loadable query={query}>
        {dues ? (
          <>
            <Card tone={tone}>
              <Muted>{dues.flat}</Muted>
              <Title>{dues.due_paise ? rupees(dues.due_paise) : t("dues.nothing")}</Title>
              {dues.due_paise && next ? <Body>{t("dues.payBy", { on: formatDate(next.due_on) })}</Body> : null}
              {dues.credit_paise ? (
                <Body>{t("dues.credit", { amount: rupees(dues.credit_paise) })}</Body>
              ) : null}
            </Card>
            {dues.due_paise ? (
              <Card>
                <Strong>{t("dues.howToPay")}</Strong>
                <Body selectable>{dues.how_to_pay || t("dues.askOffice")}</Body>
                <Muted>{t("dues.officeRecords")}</Muted>
              </Card>
            ) : null}
            <Title>{t("dues.bills")}</Title>
            {dues.bills.length ? null : <Muted>{t("common.empty")}</Muted>}
            {dues.bills.map((bill, index) => (
              <Bill key={bill.id} bill={bill} startOpen={index === 0} />
            ))}
            <Title>{t("dues.payments")}</Title>
            {dues.payments.length ? null : <Muted>{t("common.empty")}</Muted>}
            {dues.payments.map((payment) => (
              <Payment key={payment.id} payment={payment} />
            ))}
          </>
        ) : null}
      </Loadable>
    </Screen>
  );
}

function Bill({ bill, startOpen }: { bill: BillOut; startOpen: boolean }) {
  const { t } = useTranslation();
  const [open, setOpen] = useState(startOpen);
  const paid = bill.paid_paise >= bill.total_paise;
  const label = (line: BillOut["lines"][number]) => {
    if (line.kind === "late_fee") return t("dues.lateFee", { bill: line.label });
    if (line.kind === "opening_balance") return t("dues.old");
    return line.quantity > 1
      ? t("dues.area", { name: line.label, area: line.quantity, rate: rupees(line.rate_paise) })
      : line.label;
  };
  return (
    <Card onPress={() => setOpen(!open)}>
      <Row>
        <Strong style={{ flex: 1 }}>{bill.month ? formatMonth(bill.month) : t("dues.old")}</Strong>
        <Strong>{rupees(bill.total_paise)}</Strong>
      </Row>
      {bill.month ? (
        <Muted>
          {bill.lines
            .filter((line) => line.kind === "charge")
            .map((line) => line.label)
            .join(", ")}
        </Muted>
      ) : null}
      <Row>
        {bill.cancelled_at ? (
          <Chip label={t("dues.cancelled")} />
        ) : paid ? (
          <Chip tone="soft" label={t("dues.paid")} />
        ) : (
          <Chip
            tone={bill.is_overdue ? "danger" : "warn"}
            label={t("dues.payBy", { on: formatDate(bill.due_on) })}
          />
        )}
        {!paid && bill.paid_paise ? (
          <Muted>{t("dues.partPaid", { amount: rupees(bill.paid_paise) })}</Muted>
        ) : null}
      </Row>
      {open
        ? bill.lines.map((line, index) => (
            <Row key={index}>
              <Body style={{ flex: 1 }}>{label(line)}</Body>
              <Body>{rupees(line.amount_paise)}</Body>
            </Row>
          ))
        : null}
      {open ? <Muted>{t("dues.billNumber", { number: bill.number })}</Muted> : null}
    </Card>
  );
}

function Payment({ payment }: { payment: PaymentOut }) {
  const { t } = useTranslation();
  return (
    <Card>
      <Row>
        <Body style={{ flex: 1 }}>{t("dues.receipt", { number: payment.receipt_number })}</Body>
        <Strong style={payment.reversed_at ? { textDecorationLine: "line-through" } : undefined}>
          {rupees(payment.amount_paise)}
        </Strong>
      </Row>
      <Muted>
        {formatDate(payment.received_on)} · {t(`dues.method.${payment.method}`)}
        {payment.reference ? ` · ${payment.reference}` : ""}
      </Muted>
      {payment.bills.map((paid) => (
        <Muted key={paid.bill_id}>
          {t("dues.paidBill", { number: paid.number, amount: rupees(paid.amount_paise) })}
        </Muted>
      ))}
      {payment.reversed_at ? (
        <Body>{t("dues.reversed", { why: payment.reversal_reason })}</Body>
      ) : null}
    </Card>
  );
}
