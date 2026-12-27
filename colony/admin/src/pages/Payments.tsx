import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import { saveBlob } from "../api/files";
import { useSociety } from "../shell/society";
import { LoadedPages, PageHead } from "../ui/components";
import { usePaged } from "../ui/hooks";
import { RangeForm } from "../ui/RangeForm";
import { PaymentTable } from "./PaymentTable";
import { RecordPayment } from "./RecordPayment";

export function Payments() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const path = { society_id: society.id };
  const [paying, setPaying] = useState(false);
  const query = usePaged([society.id, "payments"], (before) =>
    call(
      api.GET("/api/societies/{society_id}/billing/payments", {
        params: { path, query: { before } },
      }),
    ),
  );
  return (
    <>
      <PageHead title={t("nav.payments")}>
        {access.canEditMoney && (
          <button type="button" className="primary" onClick={() => setPaying(true)}>
            {t("money.record")}
          </button>
        )}
      </PageHead>
      {paying && <RecordPayment onClose={() => setPaying(false)} />}
      <LoadedPages query={query} empty={t("money.noPayments")}>
        {(items) => <PaymentTable payments={items} showFlat />}
      </LoadedPages>
      <section className="panel">
        <h2>{t("money.exportPayments")}</h2>
        <RangeForm
          submit={t("money.export")}
          onSubmit={async (range) => {
            const blob = await call(
              api.GET("/api/societies/{society_id}/billing/payments/export", {
                params: { path, query: range },
                parseAs: "blob",
              }),
            );
            saveBlob(blob as Blob, `payments-${range.start}-to-${range.end}.csv`);
          }}
        />
      </section>
    </>
  );
}
