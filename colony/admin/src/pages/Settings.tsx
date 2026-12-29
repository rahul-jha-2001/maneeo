import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Dialog, Loaded, PageHead } from "../ui/components";
import { Check, Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { required, textOrNull, wholeNumber } from "../ui/schema";

type Category = Schemas["CategoryOut"];

export function Settings() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const [open, setOpen] = useState<{ category?: Category } | null>(null);
  const categories = useQuery({
    queryKey: [society.id, "categories"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/categories", {
          params: { path: { society_id: society.id } },
        }),
      ),
  });
  const gates = useQuery({
    queryKey: [society.id, "gates"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/gates", {
          params: { path: { society_id: society.id } },
        }),
      ),
  });
  return (
    <>
      <PageHead title={t("nav.settings")} />
      <div className="columns">
        <section className="panel">
          <h2>{t("settings.society")}</h2>
          <SocietyForm society={society} />
        </section>
        <div>
          <section className="panel">
            <header className="panel-head">
              <h2>{t("settings.categories")}</h2>
              <button type="button" onClick={() => setOpen({})}>
                {t("settings.addCategory")}
              </button>
            </header>
            <Loaded query={categories}>
              {(list) => (
                <ul className="rows">
                  {list.map((category) => (
                    <li key={category.id}>
                      <span>
                        <strong>{category.name}</strong>
                        <span className="sub">
                          {t("settings.hours")}: {category.target_hours}
                          {!category.is_active && `. ${t("common.inactive")}`}
                        </span>
                      </span>
                      <button
                        type="button"
                        aria-label={`${t("common.edit")} ${category.name}`}
                        onClick={() => setOpen({ category })}
                      >
                        {t("common.edit")}
                      </button>
                    </li>
                  ))}
                </ul>
              )}
            </Loaded>
          </section>
          <section className="panel">
            <h2>{t("settings.gates")}</h2>
            <Loaded query={gates}>
              {(list) =>
                list.length === 0 ? (
                  <p className="hint">{t("settings.noGates")}</p>
                ) : (
                  <ul className="rows">
                    {list.map((gate) => (
                      <li key={gate.id}>
                        <span>
                          <strong>{gate.name}</strong>
                          {!gate.is_active && <span className="sub">{t("common.inactive")}</span>}
                        </span>
                      </li>
                    ))}
                  </ul>
                )
              }
            </Loaded>
            <AddGate societyId={society.id} />
          </section>
        </div>
      </div>
      {open && (
        <Dialog
          title={open.category?.name ?? t("settings.addCategory")}
          onClose={() => setOpen(null)}
        >
          <CategoryForm societyId={society.id} category={open.category} done={() => setOpen(null)} />
        </Dialog>
      )}
    </>
  );
}

/** What the server takes, for the check and for the words beside the box. */
const RESPONSE = { min: 20, max: 300 };
const AUTO_CLOSE = { min: 1, max: 30 };

const societySchema = z.object({
  name: required.max(120),
  address: z.string(),
  city: z.string(),
  state: z.string(),
  pincode: z.string().regex(/^(\d{6})?$/, "errors.badPincode"),
  visitor_response_seconds: wholeNumber(RESPONSE.min, RESPONSE.max),
  gate_retention_days: wholeNumber(7, 365),
  request_auto_close_days: wholeNumber(AUTO_CLOSE.min, AUTO_CLOSE.max),
});

function SocietyForm({ society }: { society: Schemas["SocietyOut"] }) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(societySchema),
    defaultValues: {
      name: society.name,
      address: society.address ?? "",
      city: society.city ?? "",
      state: society.state ?? "",
      pincode: society.pincode ?? "",
      visitor_response_seconds: String(society.visitor_response_seconds),
      gate_retention_days: String(society.gate_retention_days),
      request_auto_close_days: String(society.request_auto_close_days),
    },
  });
  const save = useAction(async (v: z.infer<typeof societySchema>) => {
    await call(
      api.PATCH("/api/societies/{society_id}", {
        params: { path: { society_id: society.id } },
        body: {
          name: v.name,
          address: textOrNull(v.address),
          city: textOrNull(v.city),
          state: textOrNull(v.state),
          pincode: textOrNull(v.pincode),
          visitor_response_seconds: Number(v.visitor_response_seconds),
          gate_retention_days: Number(v.gate_retention_days),
          request_auto_close_days: Number(v.request_auto_close_days),
        },
      }),
    );
    // What was saved is now the unchanged form.
    form.reset(v);
  });
  const errors = form.formState.errors;
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => save.mutate(v))} action={save} submit={t("common.save")}>
      <Field label={t("common.name")} error={errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
      <Field label={t("settings.address")}>
        <textarea rows={2} {...form.register("address")} />
      </Field>
      <Field label={t("settings.city")}>
        <input {...form.register("city")} />
      </Field>
      <Field label={t("settings.state")}>
        <input {...form.register("state")} />
      </Field>
      <Field label={t("settings.pincode")} error={errors.pincode?.message}>
        <input inputMode="numeric" {...form.register("pincode")} />
      </Field>
      <Field
        label={t("settings.response")}
        hint={t("common.range", RESPONSE)}
        error={errors.visitor_response_seconds?.message}
      >
        <input inputMode="numeric" {...form.register("visitor_response_seconds")} />
      </Field>
      <Field label={t("settings.retention")} error={errors.gate_retention_days?.message}>
        <input inputMode="numeric" {...form.register("gate_retention_days")} />
      </Field>
      <Field
        label={t("settings.autoClose")}
        hint={t("common.range", AUTO_CLOSE)}
        error={errors.request_auto_close_days?.message}
      >
        <input inputMode="numeric" {...form.register("request_auto_close_days")} />
      </Field>
      {save.isSuccess && !form.formState.isDirty && (
        <p role="status" className="notice">
          {t("common.saved")}
        </p>
      )}
    </ActionForm>
  );
}

const gateSchema = z.object({ name: required.max(120) });

function AddGate({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  const form = useForm({ resolver: zodResolver(gateSchema), defaultValues: { name: "" } });
  const add = useAction(
    (body: z.infer<typeof gateSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/gates", {
          params: { path: { society_id: societyId } },
          body,
        }),
      ),
    () => form.reset(),
    t("done.gateAdded"),
  );
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("settings.addGate")}>
      <Field label={t("settings.gateName")} error={form.formState.errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
    </ActionForm>
  );
}

const categorySchema = z.object({
  name: required.max(120),
  target_hours: wholeNumber(1, 2160),
  is_active: z.boolean(),
});

function CategoryForm({
  societyId,
  category,
  done,
}: {
  societyId: string;
  category?: Category;
  done: () => void;
}) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(categorySchema),
    defaultValues: {
      name: category?.name ?? "",
      target_hours: String(category?.target_hours ?? 48),
      is_active: category?.is_active ?? true,
    },
  });
  const save = useAction((v: z.infer<typeof categorySchema>) => {
    const body = { name: v.name, target_hours: Number(v.target_hours) };
    return category
      ? call(
          api.PATCH("/api/societies/{society_id}/categories/{category_id}", {
            params: { path: { society_id: societyId, category_id: category.id } },
            body: { ...body, is_active: v.is_active },
          }),
        )
      : call(
          api.POST("/api/societies/{society_id}/categories", {
            params: { path: { society_id: societyId } },
            body,
          }),
        );
  }, done, t("done.categorySaved"));
  const errors = form.formState.errors;
  return (
    <ActionForm
      onSubmit={form.handleSubmit((v) => save.mutate(v))}
      action={save}
      submit={t(category ? "common.save" : "common.add")}
    >
      <Field label={t("common.name")} error={errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
      <Field
        label={t("settings.hours")}
        hint={t("common.range", { min: 1, max: 2160 })}
        error={errors.target_hours?.message}
      >
        <input inputMode="numeric" {...form.register("target_hours")} />
      </Field>
      {category && <Check label={t("common.active")} {...form.register("is_active")} />}
    </ActionForm>
  );
}
