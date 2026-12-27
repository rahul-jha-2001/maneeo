import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import { saveBlob } from "../api/files";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { Empty, Loaded, PageHead } from "../ui/components";
import { errorText } from "../ui/errors";
import { formatDate, localDate } from "../ui/format";
import { Check, Field, FormError } from "../ui/form";
import { useAction } from "../ui/hooks";
import { rupees } from "../ui/money";
import { RecordPayment } from "./RecordPayment";

export function Dues() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const path = { society_id: society.id };
  const [paying, setPaying] = useState(false);
  const [onlyDue, setOnlyDue] = useState(false);
  const [find, setFind] = useState("");
  const query = useQuery({
    queryKey: [society.id, "dues"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/billing/dues", { params: { path } })),
  });
  const download = useAction(async () => {
    const blob = await call(
      api.GET("/api/societies/{society_id}/billing/dues/export", {
        params: { path },
        parseAs: "blob",
      }),
    );
    saveBlob(blob as Blob, `dues-${localDate()}.csv`);
  });
  return (
    <>
      <PageHead title={t("nav.dues")}>
        <button type="button" disabled={download.isPending} onClick={() => download.mutate(undefined)}>
          {t("money.export")}
        </button>
        {access.can("money") && (
          <button type="button" className="primary" onClick={() => setPaying(true)}>
            {t("money.record")}
          </button>
        )}
      </PageHead>
      <FormError message={download.error ? errorText(t, download.error) : null} />
      {paying && <RecordPayment onClose={() => setPaying(false)} />}
      <Loaded query={query}>
        {(data) => (
          <>
            <p>
              {t("money.dueSummary", {
                amount: rupees(data.due_paise),
                flats: data.overdue_flats,
              })}
            </p>
            <div className="filters">
              <Field label={t("help.findFlat")}>
                <input type="search" value={find} onChange={(e) => setFind(e.target.value)} />
              </Field>
              <Check
                label={t("money.onlyDue")}
                checked={onlyDue}
                onChange={(e) => setOnlyDue(e.target.checked)}
              />
            </div>
            <DuesTable
              societyId={society.id}
              rows={data.rows.filter(
                (r) =>
                  (!onlyDue || r.due_paise > 0) &&
                  r.flat.toLowerCase().includes(find.trim().toLowerCase()),
              )}
            />
          </>
        )}
      </Loaded>
    </>
  );
}

function DuesTable({ rows, societyId }: { rows: Schemas["DuesRow"][]; societyId: string }) {
  const { t } = useTranslation();
  if (rows.length === 0) return <Empty>{t("money.noDues")}</Empty>;
  return (
    <table>
      <thead>
        <tr>
          <th>{t("common.flat")}</th>
          <th className="money">{t("money.billed")}</th>
          <th className="money">{t("money.paid")}</th>
          <th className="money">{t("money.due")}</th>
          <th>{t("common.status")}</th>
        </tr>
      </thead>
      <tbody>
        {rows.map((row) => (
          <tr key={row.flat_id}>
            <td data-label={t("common.flat")}>
              <Link to="/p/$societyId/dues/$flatId" params={{ societyId, flatId: row.flat_id }}>
                {row.flat}
              </Link>
            </td>
            <td data-label={t("money.billed")} className="money">
              {rupees(row.billed_paise)}
            </td>
            <td data-label={t("money.paid")} className="money">
              {rupees(row.paid_paise)}
            </td>
            <td data-label={t("money.due")} className="money">
              <strong>{rupees(row.due_paise)}</strong>
            </td>
            <td data-label={t("common.status")}>
              {row.overdue_since ? (
                <span className="chip late">
                  {t("money.overdueSince", { on: formatDate(row.overdue_since) })}
                </span>
              ) : row.credit_paise > 0 ? (
                <span className="chip status-done">
                  {t("money.credit", { amount: rupees(row.credit_paise) })}
                </span>
              ) : null}
            </td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}
