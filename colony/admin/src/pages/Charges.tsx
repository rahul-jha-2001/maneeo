import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import type { TFunction } from "i18next";
import { useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Dialog, Empty, Loaded, PageHead } from "../ui/components";
import { errorText } from "../ui/errors";
import { Check, Field, FormError } from "../ui/form";
import { useAction } from "../ui/hooks";
import { money, paiseText, rupees, toPaise } from "../ui/money";
import { required, textOrNull } from "../ui/schema";

type Charge = Schemas["ChargeHeadOut"];
const BASES = ["per_flat", "per_sqft", "chosen_flats"] as const;

/** What a charge costs, naming special amounts only when there are some. */
export function basisLine(t: TFunction, charge: Charge) {
  const count = charge.flats.length;
  const line = t(`basisLine.${charge.basis}`, { rate: rupees(charge.rate_paise), count });
  return charge.basis !== "chosen_flats" && count > 0
    ? `${line} ${t("basisLine.special", { count })}`
    : line;
}

export function Charges() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const path = { society_id: society.id };
  const [open, setOpen] = useState<{ charge?: Charge; flats?: Charge } | null>(null);
  const charges = useQuery({
    queryKey: [society.id, "charges"],
    queryFn: () =>
      call(api.GET("/api/societies/{society_id}/billing/charges", { params: { path } })),
  });
  const settings = useQuery({
    queryKey: [society.id, "billing-settings"],
    queryFn: () =>
      call(api.GET("/api/societies/{society_id}/billing/settings", { params: { path } })),
  });
  const current = charges.data?.find((c) => c.id === open?.flats?.id);
  return (
    <>
      <PageHead title={t("nav.charges")}>
        {access.can("money") && (
          <button type="button" className="primary" onClick={() => setOpen({})}>
            {t("money.addCharge")}
          </button>
        )}
      </PageHead>
      <div className="columns">
        <section className="panel">
          <h2>{t("money.priceList")}</h2>
          <Loaded query={charges}>
            {(list) =>
              list.length === 0 ? (
                <Empty>{t("money.noChargesYet")}</Empty>
              ) : (
                <ul className="rows">
                  {list.map((charge) => (
                    <li key={charge.id}>
                      <span>
                        <strong>{charge.name}</strong>
                        <span className="sub">
                          {basisLine(t, charge)}
                          {!charge.is_active && `. ${t("common.inactive")}`}
                        </span>
                      </span>
                      <span className="actions">
                        <button
                          type="button"
                          aria-label={`${t(charge.basis === "chosen_flats" ? "nav.flats" : "money.special")}: ${charge.name}`}
                          onClick={() => setOpen({ flats: charge })}
                        >
                          {t(charge.basis === "chosen_flats" ? "nav.flats" : "money.special")}
                        </button>
                        {access.can("money") && (
                          <button
                            type="button"
                            aria-label={`${t("common.edit")} ${charge.name}`}
                            onClick={() => setOpen({ charge })}
                          >
                            {t("common.edit")}
                          </button>
                        )}
                      </span>
                    </li>
                  ))}
                </ul>
              )
            }
          </Loaded>
        </section>
        <section className="panel">
          <h2>{t("money.paying")}</h2>
          <Loaded query={settings}>{(data) => <SettingsForm settings={data} />}</Loaded>
        </section>
      </div>
      {current && <FlatAmounts charge={current} onClose={() => setOpen(null)} />}
      {open && !open.flats && <ChargeForm charge={open.charge} onClose={() => setOpen(null)} />}
    </>
  );
}

const chargeSchema = z.object({
  name: required.max(120),
  basis: z.enum(BASES),
  rate: money,
  is_active: z.boolean(),
});

function ChargeForm({ charge, onClose }: { charge?: Charge; onClose: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const path = { society_id: society.id };
  const form = useForm<z.infer<typeof chargeSchema>>({
    resolver: zodResolver(chargeSchema),
    defaultValues: {
      name: charge?.name ?? "",
      basis: charge?.basis ?? "per_flat",
      rate: charge ? paiseText(charge.rate_paise) : "",
      is_active: charge?.is_active ?? true,
    },
  });
  const basis = useWatch({ control: form.control, name: "basis" });
  const errors = form.formState.errors;
  const save = useAction((v: z.infer<typeof chargeSchema>) => {
    const values = { name: v.name, rate_paise: toPaise(v.rate) };
    return charge
      ? call(
          api.PATCH("/api/societies/{society_id}/billing/charges/{charge_id}", {
            params: { path: { ...path, charge_id: charge.id } },
            body: { ...values, is_active: v.is_active },
          }),
        )
      : call(
          api.POST("/api/societies/{society_id}/billing/charges", {
            params: { path },
            body: { ...values, basis: v.basis },
          }),
        );
  }, onClose, t("done.chargeSaved"));
  return (
    <Dialog title={charge?.name ?? t("money.addCharge")} onClose={onClose}>
      <ActionForm
        onSubmit={form.handleSubmit((values) => save.mutate(values))}
        action={save}
        submit={t("common.save")}
      >
        <Field label={t("common.name")} hint={t("money.nameHint")} error={errors.name?.message}>
          <input {...form.register("name")} />
        </Field>
        {!charge && (
          <Field label={t("money.basis")}>
            <select {...form.register("basis")}>
              {BASES.map((b) => (
                <option key={b} value={b}>
                  {t(`basis.${b}`)}
                </option>
              ))}
            </select>
          </Field>
        )}
        <Field
          label={t(basis === "per_sqft" ? "money.ratePerSqft" : "money.ratePerFlat")}
          hint={charge ? t("money.rateHint") : undefined}
          error={errors.rate?.message}
        >
          <input inputMode="decimal" {...form.register("rate")} />
        </Field>
        {charge && <Check label={t("money.inUse")} {...form.register("is_active")} />}
      </ActionForm>
    </Dialog>
  );
}

const flatSchema = z.object({ flat_id: required, amount: money });

function FlatAmounts({ charge, onClose }: { charge: Charge; onClose: () => void }) {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const path = { society_id: society.id };
  // The dues list names every flat and is open to the accountant, unlike the flats page.
  const dues = useQuery({
    queryKey: [society.id, "dues"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/billing/dues", { params: { path } })),
  });
  const form = useForm({
    resolver: zodResolver(flatSchema),
    defaultValues: { flat_id: "", amount: paiseText(charge.rate_paise) },
  });
  const put = (flatId: string, amount: number | null) =>
    call(
      api.PUT("/api/societies/{society_id}/billing/charges/{charge_id}/flats/{flat_id}", {
        params: { path: { ...path, charge_id: charge.id, flat_id: flatId } },
        body: { amount_paise: amount },
      }),
    );
  const add = useAction(
    (v: z.infer<typeof flatSchema>) => put(v.flat_id, toPaise(v.amount)),
    () => form.reset(),
  );
  const remove = useAction((flatId: string) => put(flatId, null));
  const errors = form.formState.errors;
  const chosen = charge.basis === "chosen_flats";
  return (
    <Dialog title={charge.name} onClose={onClose} isDirty={form.formState.isDirty}>
      <p>{t(chosen ? "money.chosenBody" : "money.specialBody")}</p>
      <ul className="rows">
        {charge.flats.map((f) => (
          <li key={f.flat_id}>
            <span>{f.flat}</span>
            <span className="actions">
              <span className="amount">{rupees(f.amount_paise)}</span>
              {access.can("money") && (
                <button
                  type="button"
                  disabled={remove.isPending}
                  aria-label={`${t("common.remove")} ${f.flat}`}
                  onClick={() => remove.mutate(f.flat_id)}
                >
                  {t("common.remove")}
                </button>
              )}
            </span>
          </li>
        ))}
      </ul>
      <FormError message={remove.error ? errorText(t, remove.error) : null} />
      {charge.flats.length === 0 && <Empty>{t("money.noFlats")}</Empty>}
      {access.can("money") && (
        <ActionForm
          onSubmit={form.handleSubmit((values) => add.mutate(values))}
          action={add}
          submit={t("common.save")}
        >
          <Field label={t("common.flat")} error={errors.flat_id?.message}>
            <select {...form.register("flat_id")}>
              <option value="">{t("common.choose")}</option>
              {dues.data?.rows.map((r) => (
                <option key={r.flat_id} value={r.flat_id}>
                  {r.flat}
                </option>
              ))}
            </select>
          </Field>
          <Field label={t("money.perMonth")} error={errors.amount?.message}>
            <input inputMode="decimal" {...form.register("amount")} />
          </Field>
        </ActionForm>
      )}
    </Dialog>
  );
}

const settingsSchema = z.object({ late_fee: money, how_to_pay: z.string().max(2000) });

function SettingsForm({ settings }: { settings: Schemas["BillingSettingsIO"] }) {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const form = useForm({
    resolver: zodResolver(settingsSchema),
    defaultValues: {
      late_fee: paiseText(settings.late_fee_paise ?? 0),
      how_to_pay: settings.how_to_pay ?? "",
    },
  });
  const errors = form.formState.errors;
  const save = useAction(async (v: z.infer<typeof settingsSchema>) => {
    await call(
      api.PUT("/api/societies/{society_id}/billing/settings", {
        params: { path: { society_id: society.id } },
        body: { late_fee_paise: toPaise(v.late_fee), how_to_pay: textOrNull(v.how_to_pay) },
      }),
    );
    // What was saved is now the unchanged form.
    form.reset(v);
  });
  if (!access.can("money")) {
    return (
      <dl>
        <div>
          <dt>{t("money.lateFee")}</dt>
          <dd>{rupees(settings.late_fee_paise ?? 0)}</dd>
        </div>
        <div>
          <dt>{t("money.howToPay")}</dt>
          <dd className="description">{settings.how_to_pay}</dd>
        </div>
      </dl>
    );
  }
  return (
    <ActionForm
      onSubmit={form.handleSubmit((values) => save.mutate(values))}
      action={save}
      submit={t("common.save")}
    >
      <Field label={t("money.lateFee")} hint={t("money.lateFeeHint")} error={errors.late_fee?.message}>
        <input inputMode="decimal" {...form.register("late_fee")} />
      </Field>
      <Field
        label={t("money.howToPay")}
        hint={t("money.howToPayHint")}
        error={errors.how_to_pay?.message}
      >
        <textarea rows={4} {...form.register("how_to_pay")} />
      </Field>
      {save.isSuccess && !form.formState.isDirty && <p role="status">{t("common.saved")}</p>}
    </ActionForm>
  );
}
