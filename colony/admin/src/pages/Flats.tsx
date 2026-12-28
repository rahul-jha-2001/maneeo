import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { Fragment, useRef, useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { looksLikePhone } from "../auth/phone";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Dialog, Empty, Loaded, PageHead, Table } from "../ui/components";
import { Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";
import { numberOrNull, required, textOrNull, wholeNumber } from "../ui/schema";

export function Flats() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const societyId = society.id;
  const path = { society_id: societyId };
  const [block, setBlock] = useState("");
  const [q, setQ] = useState("");
  const [phoneTyped, setPhoneTyped] = useState(false);
  const [adding, setAdding] = useState<"block" | "flat" | null>(null);
  const blocks = useQuery({
    queryKey: [societyId, "blocks"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/blocks", { params: { path } })),
  });
  const flats = useQuery({
    queryKey: [societyId, "flats", block, q],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/flats", {
          params: { path, query: { block_id: block || undefined, q: q || undefined } },
        }),
      ),
  });
  const close = () => setAdding(null);
  const filters = useRef<HTMLFormElement>(null);
  const clear = () => {
    filters.current?.reset();
    setBlock("");
    setQ("");
    setPhoneTyped(false);
  };

  return (
    <>
      <PageHead title={t("nav.flats")}>
        {access.can("people") && (
          <>
            <button type="button" onClick={() => setAdding("block")}>
              {t("flats.addBlock")}
            </button>
            <button
              type="button"
              className="primary"
              disabled={!blocks.data}
              onClick={() => setAdding("flat")}
            >
              {t("flats.addFlat")}
            </button>
          </>
        )}
      </PageHead>
      <form
        ref={filters}
        className="filters"
        onSubmit={(event) => {
          event.preventDefault();
          const text = String(new FormData(event.currentTarget).get("q") ?? "").trim();
          const isPhone = looksLikePhone(text);
          setPhoneTyped(isPhone);
          if (!isPhone) setQ(text);
        }}
      >
        <Field label={t("common.block")}>
          <select value={block} onChange={(e) => setBlock(e.target.value)}>
            <option value="">{t("common.all")}</option>
            {blocks.data?.map((b) => (
              <option key={b.id} value={b.id}>
                {b.name}
              </option>
            ))}
          </select>
        </Field>
        <Field label={t("flats.search")} error={phoneTyped ? "common.noPhone" : undefined}>
          <input type="search" name="q" maxLength={60} />
        </Field>
        <button type="submit">{t("common.search")}</button>
      </form>
      <Loaded query={flats}>
        {(list) =>
          list.length === 0 ? (
            block || q ? (
              <>
                <Empty>{t("flats.noMatch")}</Empty>
                <button type="button" onClick={clear}>
                  {t("flats.clearSearch")}
                </button>
              </>
            ) : (
              <Empty>{t(access.can("people") ? "flats.empty" : "flats.none")}</Empty>
            )
          ) : (
            <Table>
              <thead>
                <tr role="row">
                  <th role="columnheader">{t("common.flat")}</th>
                  <th role="columnheader">{t("flats.floor")}</th>
                  <th role="columnheader">{t("flats.area")}</th>
                  <th role="columnheader">{t("flats.residents")}</th>
                  <th role="columnheader">{t("common.status")}</th>
                </tr>
              </thead>
              <tbody>
                {list.map((flat) => (
                  <tr role="row" key={flat.id}>
                    <td role="cell" data-label={t("common.flat")}>
                      <Link
                        to="/p/$societyId/flats/$flatId"
                        params={{ societyId, flatId: flat.id }}
                        className="nowrap"
                      >
                        {flat.label}
                      </Link>
                    </td>
                    <td role="cell" data-label={t("flats.floor")}>{flat.floor}</td>
                    <td role="cell" data-label={t("flats.area")}>{flat.area_sqft}</td>
                    <td role="cell" data-label={t("flats.residents")}>
                      {flat.residents.length === 0
                        ? t("flats.nobody")
                        : flat.residents.map((person, i) => (
                            <Fragment key={person.id}>
                              {i > 0 && ", "}
                              <PersonLink {...person} />
                            </Fragment>
                          ))}
                    </td>
                    <td role="cell" data-label={t("common.status")}>
                      {t(flat.is_active ? "common.active" : "common.inactive")}
                    </td>
                  </tr>
                ))}
              </tbody>
            </Table>
          )
        }
      </Loaded>
      {adding === "block" && (
        <Dialog title={t("flats.addBlock")} onClose={close}>
          <BlockForm societyId={societyId} done={close} />
        </Dialog>
      )}
      {adding === "flat" && (
        <Dialog title={t("flats.addFlat")} onClose={close}>
          <FlatForm societyId={societyId} blocks={blocks.data ?? []} done={close} />
        </Dialog>
      )}
    </>
  );
}

const blockSchema = z.object({ name: required.max(40), sort_order: wholeNumber(0, 10000, true) });

function BlockForm({ societyId, done }: { societyId: string; done: () => void }) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(blockSchema),
    defaultValues: { name: "", sort_order: "" },
  });
  const add = useAction(
    (v: z.infer<typeof blockSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/blocks", {
          params: { path: { society_id: societyId } },
          body: { name: v.name, sort_order: Number(v.sort_order || 0) },
        }),
      ),
    done,
    t("done.blockAdded"),
  );
  const errors = form.formState.errors;
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("common.add")}>
      <Field label={t("common.name")} error={errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
      <Field label={t("flats.order")} hint={t("common.optional")} error={errors.sort_order?.message}>
        <input inputMode="numeric" {...form.register("sort_order")} />
      </Field>
    </ActionForm>
  );
}

const flatSchema = z.object({
  block_id: z.string(),
  number: required.max(20),
  floor: wholeNumber(-10, 200, true),
  area_sqft: wholeNumber(1, 1_000_000, true),
  flat_type: z.string().max(40),
  is_active: z.boolean(),
});

/** Adds a flat, or edits one when ``flat`` is given. */
export function FlatForm({
  societyId,
  blocks,
  flat,
  done,
}: {
  societyId: string;
  blocks: Schemas["BlockOut"][];
  flat?: Schemas["FlatDetail"];
  done: () => void;
}) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(flatSchema),
    defaultValues: {
      block_id: flat?.block_id ?? blocks[0]?.id ?? "",
      number: flat?.number ?? "",
      floor: flat?.floor?.toString() ?? "",
      area_sqft: flat?.area_sqft?.toString() ?? "",
      flat_type: flat?.flat_type ?? "",
      is_active: flat?.is_active ?? true,
    },
  });
  const save = useAction((v: z.infer<typeof flatSchema>) => {
    const body = {
      number: v.number,
      floor: numberOrNull(v.floor),
      area_sqft: numberOrNull(v.area_sqft),
      flat_type: textOrNull(v.flat_type),
    };
    return flat
      ? call(
          api.PATCH("/api/societies/{society_id}/flats/{flat_id}", {
            params: { path: { society_id: societyId, flat_id: flat.id } },
            body: { ...body, is_active: v.is_active },
          }),
        )
      : call(
          api.POST("/api/societies/{society_id}/flats", {
            params: { path: { society_id: societyId } },
            body: { ...body, block_id: v.block_id || null },
          }),
        );
  }, done, t(flat ? "done.flatSaved" : "done.flatAdded"));
  const errors = form.formState.errors;
  return (
    <ActionForm
      onSubmit={form.handleSubmit((v) => save.mutate(v))}
      action={save}
      submit={t(flat ? "common.save" : "common.add")}
    >
      {!flat && blocks.length > 0 && (
        <Field label={t("common.block")}>
          <select {...form.register("block_id")}>
            <option value="">{t("flats.noBlock")}</option>
            {blocks.map((b) => (
              <option key={b.id} value={b.id}>
                {b.name}
              </option>
            ))}
          </select>
        </Field>
      )}
      <Field label={t("flats.number")} error={errors.number?.message}>
        <input {...form.register("number")} />
      </Field>
      <Field label={t("flats.floor")} hint={t("common.optional")} error={errors.floor?.message}>
        <input inputMode="numeric" {...form.register("floor")} />
      </Field>
      <Field label={t("flats.area")} hint={t("common.optional")} error={errors.area_sqft?.message}>
        <input inputMode="numeric" {...form.register("area_sqft")} />
      </Field>
      <Field label={t("flats.type")} hint={t("common.optional")}>
        <input {...form.register("flat_type")} />
      </Field>
      {flat && (
        <label className="check">
          <input type="checkbox" {...form.register("is_active")} />
          <span>{t("flats.inUse")}</span>
        </label>
      )}
    </ActionForm>
  );
}
