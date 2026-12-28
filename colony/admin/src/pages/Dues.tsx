import { useQuery } from "@tanstack/react-query";
import { Link, useNavigate, useSearch } from "@tanstack/react-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import { saveBlob } from "../api/files";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { Empty, Loaded, PageHead, Table } from "../ui/components";
import { errorText } from "../ui/errors";
import { formatDate, localDate } from "../ui/format";
import { Check, Field, FormError } from "../ui/form";
import { useAction } from "../ui/hooks";
import { rupees } from "../ui/money";
import { RecordPayment } from "./RecordPayment";

export interface DuesSearch {
  owing?: boolean;
  find?: string;
}

export function Dues() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const path = { society_id: society.id };
  const [paying, setPaying] = useState(false);
  // The filters live in the address, so coming back from a flat keeps them.
  const search: DuesSearch = useSearch({ strict: false });
  const navigate = useNavigate();
  const onlyDue = search.owing ?? false;
  const find = search.find ?? "";
  const set = (next: DuesSearch) =>
    void navigate({
      to: "/p/$societyId/dues",
      params: { societyId: society.id },
      search: { ...search, ...next },
      replace: true,
    });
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
                <input type="search" value={find} onChange={(e) => set({ find: e.target.value || undefined })} />
              </Field>
              <Check
                label={t("money.onlyDue")}
                checked={onlyDue}
                onChange={(e) => set({ owing: e.target.checked || undefined })}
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
    <Table>
      <thead>
        <tr role="row">
          <th role="columnheader">{t("common.flat")}</th>
          <th role="columnheader" className="money">{t("money.billed")}</th>
          <th role="columnheader" className="money">{t("money.paid")}</th>
          <th role="columnheader" className="money">{t("money.due")}</th>
          <th role="columnheader">{t("common.status")}</th>
        </tr>
      </thead>
      <tbody>
        {rows.map((row) => (
          <tr role="row" key={row.flat_id}>
            <td role="cell" data-label={t("common.flat")}>
              <Link
                to="/p/$societyId/dues/$flatId"
                params={{ societyId, flatId: row.flat_id }}
                className="nowrap"
              >
                {row.flat}
              </Link>
            </td>
            <td role="cell" data-label={t("money.billed")} className="money">
              {rupees(row.billed_paise)}
            </td>
            <td role="cell" data-label={t("money.paid")} className="money">
              {rupees(row.paid_paise)}
            </td>
            <td role="cell" data-label={t("money.due")} className="money">
              <strong>{rupees(row.due_paise)}</strong>
            </td>
            <td role="cell" data-label={t("common.status")}>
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
    </Table>
  );
}
