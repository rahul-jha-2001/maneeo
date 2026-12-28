import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Dialog } from "../ui/components";
import { localDate } from "../ui/format";
import { Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { paiseText, positiveMoney, rupees, toPaise } from "../ui/money";
import { required, textOrNull } from "../ui/schema";

const METHODS = ["cash", "upi", "bank_transfer", "cheque"] as const;

const schema = z
  .object({
    flat_id: required,
    method: z.enum(METHODS),
    amount: positiveMoney,
    reference: z.string().max(200),
    received_on: required,
  })
  .refine((v) => v.method === "cash" || v.reference.trim() !== "", {
    path: ["reference"],
    message: "errors.required",
  });

export function RecordPayment({ flatId, onClose }: { flatId?: string; onClose: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  // One id for this form, so pressing save again after a lost reply records it once.
  const [id] = useState(() => crypto.randomUUID());
  const [saved, setSaved] = useState<Schemas["PaymentOut"] | null>(null);
  const path = { society_id: society.id };
  const dues = useQuery({
    queryKey: [society.id, "dues"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/billing/dues", { params: { path } })),
  });
  const form = useForm<z.infer<typeof schema>>({
    resolver: zodResolver(schema),
    defaultValues: {
      flat_id: flatId ?? "",
      method: "cash",
      amount: "",
      reference: "",
      received_on: localDate(),
    },
  });
  const [chosen, method, amount] = useWatch({
    control: form.control,
    name: ["flat_id", "method", "amount"],
  });
  const row = dues.data?.rows.find((r) => r.flat_id === chosen);
  const due = row?.due_paise ?? 0;
  // Allowed, as an advance, but a slipped digit should be seen before it becomes a receipt.
  const extra = row && positiveMoney.safeParse(amount).success ? toPaise(amount) - due : 0;
  const errors = form.formState.errors;
  const save = useAction(
    (values: z.infer<typeof schema>) =>
      call(
        api.POST("/api/societies/{society_id}/billing/payments", {
          params: { path },
          body: {
            id,
            flat_id: values.flat_id,
            method: values.method,
            amount_paise: toPaise(values.amount),
            reference: values.method === "cash" ? null : textOrNull(values.reference),
            received_on: values.received_on,
          },
        }),
      ),
    setSaved,
  );
  if (saved) {
    return (
      <Dialog key="recorded" title={t("money.recorded")} onClose={onClose}>
        <p>
          {t("money.receiptFor", {
            number: saved.receipt_number,
            flat: saved.flat,
            amount: rupees(saved.amount_paise),
          })}
        </p>
        <button type="button" className="primary" data-autofocus onClick={onClose}>
          {t("common.close")}
        </button>
      </Dialog>
    );
  }
  return (
    <Dialog title={t("money.record")} onClose={onClose}>
      <ActionForm
        onSubmit={form.handleSubmit((values) => save.mutate(values))}
        action={save}
        submit={t("money.record")}
      >
        <Field
          label={t("common.flat")}
          error={errors.flat_id?.message}
          hint={
            row && (
              <>
                {t("money.dueNow", { amount: rupees(due) })}{" "}
                {due > 0 && (
                  <button
                    type="button"
                    className="link"
                    onClick={() =>
                      form.setValue("amount", paiseText(due), {
                        shouldDirty: true,
                        shouldValidate: form.formState.isSubmitted,
                      })
                    }
                  >
                    {t("money.fill", { amount: rupees(due) })}
                  </button>
                )}
              </>
            )
          }
        >
          <select {...form.register("flat_id")} disabled={flatId !== undefined}>
            <option value="">{t("common.choose")}</option>
            {dues.data?.rows.map((r) => (
              <option key={r.flat_id} value={r.flat_id}>
                {r.flat}
              </option>
            ))}
          </select>
        </Field>
        <Field
          label={t("money.amount")}
          error={errors.amount?.message}
          hint={
            extra > 0 && (
              <span className="warn">{t("money.overDue", { amount: rupees(extra) })}</span>
            )
          }
        >
          <input inputMode="decimal" {...form.register("amount")} />
        </Field>
        <Field label={t("money.how")}>
          <select {...form.register("method")}>
            {METHODS.map((m) => (
              <option key={m} value={m}>
                {t(`method.${m}`)}
              </option>
            ))}
          </select>
        </Field>
        {method !== "cash" && (
          <Field label={t("money.reference")} error={errors.reference?.message}>
            <input {...form.register("reference")} />
          </Field>
        )}
        <Field label={t("money.receivedOn")} error={errors.received_on?.message}>
          <input type="date" max={localDate()} {...form.register("received_on")} />
        </Field>
      </ActionForm>
    </Dialog>
  );
}
