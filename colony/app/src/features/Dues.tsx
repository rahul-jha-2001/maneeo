import { router } from "expo-router";
import { useTranslation } from "react-i18next";

import type { DuesList, FlatDues } from "../api/types";
import { Body, Card, Chip, Group, Line, Loadable, Muted, Row, Strong, Title } from "../ui";
import { useGet } from "./api";
import { formatDate, rupees } from "./format";

const open = (societyId: string, flatId: string) =>
  router.push({ pathname: "/dues/[id]", params: { id: flatId, societyId } });

/** What this flat owes, on the resident's home. Says nothing before the first bill. */
export function DuesCard({ societyId, flatId }: { societyId: string; flatId: string }) {
  const { t } = useTranslation();
  const { data } = useGet<FlatDues>(`/api/societies/${societyId}/billing/flats/${flatId}`);
  if (!data || (!data.bills.length && !data.payments.length)) return null;
  const late = data.bills.some((b) => b.is_overdue);
  return (
    <Group>
      <Line icon="currency-inr" onPress={() => open(societyId, flatId)}>
        <Row>
          <Body style={{ flex: 1 }}>{t("dues.title")}</Body>
          {late ? <Chip tone="danger" label={t("dues.overdue")} /> : null}
          <Strong>{data.due_paise ? rupees(data.due_paise) : t("dues.nothing")}</Strong>
        </Row>
      </Line>
    </Group>
  );
}

/** For the accountant: who is late. Recording payments is done on the website. */
export function AccountantHome({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  const query = useGet<DuesList>(`/api/societies/${societyId}/billing/dues`);
  const late = query.data?.rows.filter((r) => r.overdue_since) ?? [];
  return (
    <>
      <Title>{t("dues.toCollect", { amount: rupees(query.data?.due_paise ?? 0) })}</Title>
      <Muted>{t("dues.useWebsite")}</Muted>
      <Loadable query={query}>
        <Strong>{t("dues.lateFlats", { count: late.length })}</Strong>
        {late.map((r) => (
          <Card key={r.flat_id} onPress={() => open(societyId, r.flat_id)}>
            <Row>
              <Body style={{ flex: 1 }}>{r.flat}</Body>
              <Strong>{rupees(r.due_paise)}</Strong>
            </Row>
            <Muted>{t("dues.since", { on: formatDate(r.overdue_since!) })}</Muted>
          </Card>
        ))}
      </Loadable>
    </>
  );
}
