import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useNavigate } from "@tanstack/react-router";
import { useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import { uploadPhotos } from "../api/files";
import { ActionForm } from "../ui/ActionForm";
import { Dialog } from "../ui/components";
import { Check, Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { required, textOrNull } from "../ui/schema";

const COMMON = "common";
const schema = z
  .object({
    place: required,
    location: z.string().trim().max(200),
    category_id: required,
    title: required.max(200),
    description: z.string().max(4000),
    urgent: z.boolean(),
    photos: z.custom<FileList>().optional(),
  })
  .refine((v) => v.place !== COMMON || v.location !== "", {
    path: ["location"],
    message: "errors.required",
  });

/** The office writes down what a resident said on the phone or at the desk. */
export function NewRequest({ societyId, onClose }: { societyId: string; onClose: () => void }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  // One id for this form, so pressing save again after a lost reply makes no second request.
  const [id] = useState(() => crypto.randomUUID());
  const path = { society_id: societyId };
  const flats = useQuery({
    queryKey: [societyId, "flats", "all"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/flats", { params: { path } })),
  });
  const categories = useQuery({
    queryKey: [societyId, "categories"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/categories", { params: { path } })),
  });
  const form = useForm({
    resolver: zodResolver(schema),
    defaultValues: {
      place: "",
      location: "",
      category_id: "",
      title: "",
      description: "",
      urgent: false,
    },
  });
  const place = useWatch({ control: form.control, name: "place" });
  const save = useAction(
    async (values: z.infer<typeof schema>) => {
      const common = values.place === COMMON;
      return call(
        api.POST("/api/societies/{society_id}/requests", {
          params: { path },
          body: {
            id,
            flat_id: common ? null : values.place,
            location_note: common ? values.location : null,
            category_id: values.category_id,
            title: values.title,
            description: textOrNull(values.description),
            priority: values.urgent ? "urgent" : "normal",
            photo_ids: await uploadPhotos(societyId, values.photos),
          },
        }),
      );
    },
    (request) =>
      void navigate({
        to: "/p/$societyId/requests/$requestId",
        params: { societyId, requestId: request.id },
      }),
  );
  const errors = form.formState.errors;
  return (
    <Dialog title={t("requests.new")} onClose={onClose}>
      <p className="hint">{t("requests.newHint")}</p>
      <ActionForm
        onSubmit={form.handleSubmit((values) => save.mutate(values))}
        action={save}
        submit={t("requests.save")}
      >
        <Field label={t("requests.forWhom")} error={errors.place?.message}>
          <select {...form.register("place")}>
            <option value="">{t("common.choose")}</option>
            <option value={COMMON}>{t("requests.commonArea")}</option>
            {flats.data
              ?.filter((flat) => flat.is_active)
              .map((flat) => (
                <option key={flat.id} value={flat.id}>
                  {flat.label}
                </option>
              ))}
          </select>
        </Field>
        {place === COMMON && (
          <Field label={t("requests.location")} error={errors.location?.message}>
            <input {...form.register("location")} />
          </Field>
        )}
        <Field label={t("requests.category")} error={errors.category_id?.message}>
          <select {...form.register("category_id")}>
            <option value="">{t("common.choose")}</option>
            {categories.data
              ?.filter((category) => category.is_active)
              .map((category) => (
                <option key={category.id} value={category.id}>
                  {category.name}
                </option>
              ))}
          </select>
        </Field>
        <Field label={t("requests.what")} error={errors.title?.message}>
          <input {...form.register("title")} />
        </Field>
        <Field label={t("requests.details")} hint={t("common.optional")}>
          <textarea rows={3} {...form.register("description")} />
        </Field>
        <Check label={t("requests.makeUrgent")} {...form.register("urgent")} />
        <Field label={t("common.addPhotos")}>
          <input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            multiple
            {...form.register("photos")}
          />
        </Field>
      </ActionForm>
    </Dialog>
  );
}
