import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import { uploadPhotos } from "../api/files";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { ActionsHeading, Dialog, Empty, Loaded, PageHead, Table } from "../ui/components";
import { formatDate, localDate } from "../ui/format";
import { Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { positiveMoney, rupees, toPaise } from "../ui/money";
import { RangeForm, type Range } from "../ui/RangeForm";
import { ReasonDialog } from "../ui/ReasonDialog";
import { required, textOrNull } from "../ui/schema";

type Expense = Schemas["ExpenseOut"];

export function Expenses() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const [adding, setAdding] = useState(false);
  const [cancelling, setCancelling] = useState<Expense | null>(null);
  const [range, setRange] = useState<Range>({
    start: `${localDate().slice(0, 7)}-01`,
    end: localDate(),
  });
  const query = useQuery({
    queryKey: [society.id, "expenses", range],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/billing/expenses", {
          params: { path: { society_id: society.id }, query: range },
        }),
      ),
  });
  return (
    <>
      <PageHead title={t("nav.expenses")}>
        {access.can("money") && (
          <button type="button" className="primary" onClick={() => setAdding(true)}>
            {t("money.addExpense")}
          </button>
        )}
      </PageHead>
      <RangeForm submit={t("money.show")} onSubmit={async (next) => setRange(next)} />
      <Loaded query={query}>
        {(data) =>
          data.items.length === 0 ? (
            <Empty>{t("money.noExpenses")}</Empty>
          ) : (
            <>
              <p>
                <strong>{t("money.spent", { amount: rupees(data.total_paise) })}</strong>
              </p>
              <Table>
                <thead>
                  <tr role="row">
                    <th role="columnheader">{t("money.spentOn")}</th>
                    <th role="columnheader">{t("money.category")}</th>
                    <th role="columnheader">{t("money.payee")}</th>
                    <th role="columnheader" className="money">{t("money.amount")}</th>
                    <th role="columnheader">{t("money.recordedBy")}</th>
                    <ActionsHeading />
                  </tr>
                </thead>
                <tbody>
                  {data.items.map((e) => (
                    <tr role="row" key={e.id} className={e.cancelled_at ? "struck" : undefined}>
                      <td role="cell" data-label={t("money.spentOn")}>{formatDate(e.spent_on)}</td>
                      <td role="cell" data-label={t("money.category")}>
                        <span>{e.category}</span>
                        {e.note && <span className="sub">{e.note}</span>}
                      </td>
                      <td role="cell" data-label={t("money.payee")}>
                        <span>{e.payee}</span>
                        {e.photo && (
                          <a className="sub" href={e.photo.url} target="_blank" rel="noreferrer">
                            {t("money.billPhoto")}
                          </a>
                        )}
                      </td>
                      <td role="cell" data-label={t("money.amount")} className="money">
                        <span className="amount">{rupees(e.amount_paise)}</span>
                      </td>
                      <td role="cell" data-label={t("money.recordedBy")}>{e.recorded_by}</td>
                      <td role="cell" className="actions">
                        {e.cancelled_at ? (
                          <span className="sub">{t("money.cancelled", { why: e.cancel_reason })}</span>
                        ) : access.can("money") ? (
                          <button type="button" onClick={() => setCancelling(e)}>
                            {t("money.wrongEntry")}
                          </button>
                        ) : null}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </Table>
            </>
          )
        }
      </Loaded>
      {adding && <AddExpense onClose={() => setAdding(false)} />}
      {cancelling && (
        <ReasonDialog
          said={t("done.saved")}
          title={t("money.cancelExpense")}
          body={`${cancelling.payee}, ${rupees(cancelling.amount_paise)}`}
          submit={t("money.undo")}
          onSubmit={(reason) =>
            call(
              api.POST("/api/societies/{society_id}/billing/expenses/{expense_id}/cancel", {
                params: { path: { society_id: society.id, expense_id: cancelling.id } },
                body: { reason },
              }),
            )
          }
          onClose={() => setCancelling(null)}
        />
      )}
    </>
  );
}

const schema = z.object({
  spent_on: required,
  category: required.max(120),
  payee: required.max(120),
  amount: positiveMoney,
  note: z.string().max(2000),
  photo: z.custom<FileList>().optional(),
});

function AddExpense({ onClose }: { onClose: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const [id] = useState(() => crypto.randomUUID());
  const form = useForm<z.infer<typeof schema>>({
    resolver: zodResolver(schema),
    defaultValues: { spent_on: localDate(), category: "", payee: "", amount: "", note: "" },
  });
  const errors = form.formState.errors;
  const save = useAction(async (v: z.infer<typeof schema>) => {
    const [photo] = await uploadPhotos(society.id, v.photo, "expense");
    return call(
      api.POST("/api/societies/{society_id}/billing/expenses", {
        params: { path: { society_id: society.id } },
        body: {
          id,
          spent_on: v.spent_on,
          category: v.category,
          payee: v.payee,
          amount_paise: toPaise(v.amount),
          note: textOrNull(v.note),
          photo_id: photo ?? null,
        },
      }),
    );
  }, onClose);
  return (
    <Dialog title={t("money.addExpense")} onClose={onClose}>
      <ActionForm
        onSubmit={form.handleSubmit((values) => save.mutate(values))}
        action={save}
        submit={t("common.save")}
      >
        <Field label={t("money.category")} hint={t("money.categoryHint")} error={errors.category?.message}>
          <input {...form.register("category")} />
        </Field>
        <Field label={t("money.payee")} error={errors.payee?.message}>
          <input {...form.register("payee")} />
        </Field>
        <Field label={t("money.amount")} error={errors.amount?.message}>
          <input inputMode="decimal" {...form.register("amount")} />
        </Field>
        <Field label={t("money.spentOn")} error={errors.spent_on?.message}>
          <input type="date" max={localDate()} {...form.register("spent_on")} />
        </Field>
        <Field label={t("common.note")}>
          <input {...form.register("note")} />
        </Field>
        <Field label={t("money.billPhoto")}>
          <input type="file" accept="image/jpeg,image/png,image/webp" {...form.register("photo")} />
        </Field>
      </ActionForm>
    </Dialog>
  );
}
