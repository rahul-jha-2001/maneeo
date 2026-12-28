import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { Fragment, useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import { uploadPhotos } from "../api/files";
import type { Schemas } from "../api/types";
import { normalizePhone } from "../auth/phone";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { ActionsHeading, Confirm, Dialog, Empty, Loaded, PageHead, Table } from "../ui/components";
import { errorText } from "../ui/errors";
import { formatDateTime } from "../ui/format";
import { Check, Field, FormError } from "../ui/form";
import { useAction } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";
import { Phone } from "../ui/Phone";
import { optionalPhone, required } from "../ui/schema";

type Help = Schemas["DailyHelpOut"];
const RELATIONS = ["maid", "cook", "driver", "nanny", "gardener", "helper"] as const;

export function DailyHelp() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const societyId = society.id;
  const path = { society_id: societyId };
  const [open, setOpen] = useState<{ help?: Help } | null>(null);
  const close = () => setOpen(null);
  const [stopping, setStopping] = useState<Help | null>(null);
  const list = useQuery({
    queryKey: [societyId, "daily-help"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/daily-help", { params: { path } })),
  });
  const flats = useQuery({
    queryKey: [societyId, "flats", "all"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/flats", { params: { path } })),
  });
  const setActive = (help: Help, is_active: boolean) =>
    call(
      api.PATCH("/api/societies/{society_id}/daily-help/{daily_help_id}", {
        params: { path: { ...path, daily_help_id: help.id } },
        body: { is_active },
      }),
    );
  const resume = useAction((help: Help) => setActive(help, true), undefined, t("done.codeStarted"));
  // Someone would be refused at the gate, so this one asks first.
  const stop = useAction(
    (help: Help) => setActive(help, false),
    () => setStopping(null),
    t("done.codeStopped"),
  );

  return (
    <>
      <PageHead title={t("nav.daily-help")}>
        <button type="button" className="primary" disabled={!flats.data} onClick={() => setOpen({})}>
          {t("help.add")}
        </button>
      </PageHead>
      <FormError message={resume.error ? errorText(t, resume.error) : null} />
      <Loaded query={list}>
        {(items) =>
          items.length === 0 ? (
            <Empty>{t("help.empty")}</Empty>
          ) : (
            <Table>
              <thead>
                <tr role="row">
                  <th role="columnheader">{t("common.name")}</th>
                  <th role="columnheader">{t("help.work")}</th>
                  <th role="columnheader">{t("help.code")}</th>
                  <th role="columnheader">{t("common.flat")}</th>
                  <th role="columnheader">{t("common.status")}</th>
                  <ActionsHeading />
                </tr>
              </thead>
              <tbody>
                {items.map((help) => (
                  <tr role="row" key={help.id}>
                    <td role="cell" data-label={t("common.name")}>
                      {help.photo && <img className="face" src={help.photo.url} alt="" />}
                      <PersonLink id={help.user_id} name={help.name} />
                      <span className="sub">
                        <Phone number={help.phone} />
                      </span>
                    </td>
                    <td role="cell" data-label={t("help.work")}>
                      {help.relations.map((r) => t(`relation.${r}`)).join(", ")}
                    </td>
                    <td role="cell" data-label={t("help.code")} className="code">
                      {help.code}
                    </td>
                    <td role="cell" data-label={t("common.flat")}>
                      <span>
                        {help.flats.map((flat, i) => (
                          <Fragment key={flat.id}>
                            {i > 0 && ", "}
                            <Link
                              to="/p/$societyId/flats/$flatId"
                              params={{ societyId, flatId: flat.id }}
                              className="nowrap"
                            >
                              {flat.label}
                            </Link>
                          </Fragment>
                        ))}
                      </span>
                    </td>
                    <td role="cell" data-label={t("common.status")}>
                      {t(help.is_active ? "common.active" : "common.inactive")}
                      {help.inside_since && (
                        <span className="sub">
                          {t("help.inside", { at: formatDateTime(help.inside_since) })}
                        </span>
                      )}
                    </td>
                    <td role="cell" className="actions">
                      <button
                        type="button"
                        aria-label={`${t("common.edit")} ${help.name}`}
                        disabled={!flats.data}
                        onClick={() => setOpen({ help })}
                      >
                        {t("common.edit")}
                      </button>
                      <button
                        type="button"
                        aria-label={`${t(help.is_active ? "help.stop" : "help.resume")}: ${help.name}`}
                        disabled={resume.isPending}
                        onClick={() => (help.is_active ? setStopping(help) : resume.mutate(help))}
                      >
                        {t(help.is_active ? "help.stop" : "help.resume")}
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </Table>
          )
        }
      </Loaded>
      {stopping && (
        <Confirm
          title={t("help.stop")}
          body={t("help.stopBody", { name: stopping.name })}
          action={t("help.stop")}
          busy={stop.isPending}
          error={stop.error}
          onConfirm={() => stop.mutate(stopping)}
          onClose={() => setStopping(null)}
        />
      )}
      {open && flats.data && (
        <Dialog title={open.help?.name ?? t("help.add")} onClose={close}>
          <HelpForm societyId={societyId} flats={flats.data} help={open.help} done={close} />
        </Dialog>
      )}
    </>
  );
}

const schema = z.object({
  name: z.string(),
  phone: z.string(),
  relation: z.enum(["", ...RELATIONS]),
  photo: z.custom<FileList>().optional(),
  removePhoto: z.boolean(),
});

/** Name and phone are asked only for someone new; later they are on the person's page. */
const newSchema = schema.extend({ name: required.max(120), phone: optionalPhone });

function HelpForm({
  societyId,
  flats,
  help,
  done,
}: {
  societyId: string;
  flats: Schemas["FlatOut"][];
  help?: Help;
  done: () => void;
}) {
  const { t } = useTranslation();
  const [ids, setIds] = useState(() => help?.flats.map((f) => f.id) ?? []);
  const [find, setFind] = useState("");
  const [noFlat, setNoFlat] = useState(false);
  // Different work in different flats stays as it is unless one is chosen.
  const mixed = (help?.relations.length ?? 0) > 1;
  const usual = help ? (mixed ? "" : (help.relations[0] ?? "")) : "maid";
  const form = useForm({
    resolver: zodResolver(help ? schema : newSchema),
    defaultValues: { name: "", phone: "", relation: usual, removePhoto: false },
  });
  const save = useAction(async (v: z.infer<typeof schema>) => {
    const [photo] = await uploadPhotos(societyId, v.photo, "daily_help");
    // Left out, the server keeps the photo it has.
    const picture = photo ? { photo_id: photo } : v.removePhoto ? { photo_id: null } : {};
    return help
      ? call(
          api.PATCH("/api/societies/{society_id}/daily-help/{daily_help_id}", {
            params: { path: { society_id: societyId, daily_help_id: help.id } },
            body: {
              flat_ids: ids,
              ...(v.relation && v.relation !== usual ? { relation: v.relation } : {}),
              ...picture,
            },
          }),
        )
      : call(
          api.POST("/api/societies/{society_id}/daily-help", {
            params: { path: { society_id: societyId } },
            body: {
              name: v.name,
              phone: v.phone ? normalizePhone(v.phone) : null,
              relation: v.relation || "helper",
              flat_ids: ids,
              ...picture,
            },
          }),
        );
  }, done, t(help ? "done.helpSaved" : "done.helpAdded"));
  const errors = form.formState.errors;
  const shown = flats.filter((f) => f.label.toLowerCase().includes(find.trim().toLowerCase()));
  return (
    <ActionForm
      onSubmit={form.handleSubmit((v) => {
        // Someone new must work somewhere.
        setNoFlat(!help && ids.length === 0);
        if (help || ids.length > 0) save.mutate(v);
      })}
      action={save}
      submit={t(help ? "common.save" : "common.add")}
    >
      {!help && (
        <>
          <Field label={t("common.name")} error={errors.name?.message}>
            <input {...form.register("name")} />
          </Field>
          <Field label={t("common.phone")} hint={t("common.optional")} error={errors.phone?.message}>
            <input type="tel" {...form.register("phone")} />
          </Field>
        </>
      )}
      <Field label={t("help.work")}>
        <select {...form.register("relation")}>
          {mixed && <option value="">{t("help.keep")}</option>}
          {RELATIONS.map((r) => (
            <option key={r} value={r}>
              {t(`relation.${r}`)}
            </option>
          ))}
        </select>
      </Field>
      <Field label={t("common.photo")} hint={t("help.photoHint")}>
        <input type="file" accept="image/jpeg,image/png,image/webp" {...form.register("photo")} />
      </Field>
      {help?.photo && <Check label={t("help.removePhoto")} {...form.register("removePhoto")} />}
      <fieldset>
        <legend>
          {t("help.flats")} ({t("help.selected", { count: ids.length })})
        </legend>
        <input
          type="search"
          aria-label={t("help.findFlat")}
          placeholder={t("help.findFlat")}
          value={find}
          onChange={(e) => setFind(e.target.value)}
        />
        <div className="picker">
          {shown.map((flat) => (
            <Check
              key={flat.id}
              label={flat.label}
              checked={ids.includes(flat.id)}
              onChange={(e) =>
                setIds(e.target.checked ? [...ids, flat.id] : ids.filter((id) => id !== flat.id))
              }
            />
          ))}
        </div>
        {noFlat && ids.length === 0 && (
          <span className="field-error" role="alert">
            {t("help.pickFlat")}
          </span>
        )}
      </fieldset>
    </ActionForm>
  );
}
