import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { Trans, useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { ActionsHeading, Dialog, Empty, Loaded, PageHead, Table } from "../ui/components";
import { Check, Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { required } from "../ui/schema";

type Slot = Schemas["ParkingSlotOut"];
const KINDS = ["car", "two_wheeler", "any"] as const;
const SHOWN = ["all", "free", "given"] as const;

export function Parking() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const societyId = society.id;
  const canEdit = access.can("people");
  const [shown, setShown] = useState<(typeof SHOWN)[number]>("all");
  const [open, setOpen] = useState<{ slot?: Slot } | null>(null);
  const slots = useQuery({
    queryKey: [societyId, "parking"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/parking-slots", {
          params: { path: { society_id: societyId } },
        }),
      ),
  });
  return (
    <>
      <PageHead title={t("nav.parking")}>
        {canEdit && (
          <button type="button" className="primary" onClick={() => setOpen({})}>
            {t("parking.add")}
          </button>
        )}
      </PageHead>
      <div className="filters">
        <Field label={t("parking.show")}>
          <select value={shown} onChange={(e) => setShown(e.target.value as typeof shown)}>
            {SHOWN.map((value) => (
              <option key={value} value={value}>
                {t(value === "all" ? "common.all" : `parking.${value}`)}
              </option>
            ))}
          </select>
        </Field>
      </div>
      <Loaded query={slots}>
        {(all) => {
          const list = all.filter((slot) =>
            shown === "all"
              ? true
              : shown === "given"
                ? slot.flat !== null
                : slot.flat === null && slot.is_active,
          );
          if (list.length === 0) return <Empty>{t("parking.empty")}</Empty>;
          return (
            <Table>
              <thead>
                <tr role="row">
                  <th role="columnheader">{t("parking.number")}</th>
                  <th role="columnheader">{t("parking.kind")}</th>
                  <th role="columnheader">{t("common.status")}</th>
                  {canEdit && <ActionsHeading />}
                </tr>
              </thead>
              <tbody>
                {list.map((slot) => (
                  <tr role="row" key={slot.id}>
                    <td role="cell" data-label={t("parking.number")}>{slot.number}</td>
                    <td role="cell" data-label={t("parking.kind")}>{t(`slotKind.${slot.kind}`)}</td>
                    <td role="cell" data-label={t("common.status")}>
                      {slot.flat ? (
                        <span>
                          <Trans
                            i18nKey="parking.givenTo"
                            values={{ flat: slot.flat.label }}
                            components={{
                              flat: (
                                <Link
                                  to="/p/$societyId/flats/$flatId"
                                  params={{ societyId, flatId: slot.flat.id }}
                                  className="nowrap"
                                />
                              ),
                            }}
                          />
                        </span>
                      ) : (
                        t(slot.is_active ? "parking.free" : "parking.outOfUse")
                      )}
                    </td>
                    {canEdit && (
                      <td role="cell" className="actions">
                        <button
                          type="button"
                          aria-label={`${t("common.edit")} ${slot.number}`}
                          onClick={() => setOpen({ slot })}
                        >
                          {t("common.edit")}
                        </button>
                      </td>
                    )}
                  </tr>
                ))}
              </tbody>
            </Table>
          );
        }}
      </Loaded>
      {open && (
        <Dialog title={open.slot?.number ?? t("parking.add")} onClose={() => setOpen(null)}>
          <SlotForm slot={open.slot} done={() => setOpen(null)} />
        </Dialog>
      )}
    </>
  );
}

const schema = z.object({
  number: required.max(20),
  kind: z.enum(KINDS),
  flat_id: z.string(),
  out: z.boolean(),
});

function SlotForm({ slot, done }: { slot?: Slot; done: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const path = { society_id: society.id };
  const flats = useQuery({
    queryKey: [society.id, "flats", "all"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/flats", { params: { path } })),
  });
  const form = useForm({
    resolver: zodResolver(schema),
    defaultValues: {
      number: slot?.number ?? "",
      kind: slot?.kind ?? "car",
      flat_id: slot?.flat?.id ?? "",
      out: slot ? !slot.is_active : false,
    },
  });
  const out = useWatch({ control: form.control, name: "out" });
  const save = useAction((v: z.infer<typeof schema>) => {
    const body = { number: v.number, kind: v.kind, flat_id: v.out ? null : v.flat_id || null };
    return slot
      ? call(
          api.PATCH("/api/societies/{society_id}/parking-slots/{slot_id}", {
            params: { path: { ...path, slot_id: slot.id } },
            body: { ...body, is_active: !v.out },
          }),
        )
      : call(api.POST("/api/societies/{society_id}/parking-slots", { params: { path }, body }));
  }, done, t("done.slotSaved"));
  return (
    <Loaded query={flats}>
      {(list) => (
        <ActionForm
          onSubmit={form.handleSubmit((v) => save.mutate(v))}
          action={save}
          submit={t(slot ? "common.save" : "common.add")}
        >
          <Field label={t("parking.number")} error={form.formState.errors.number?.message}>
            <input {...form.register("number")} />
          </Field>
          <Field label={t("parking.kind")}>
            <select {...form.register("kind")}>
              {KINDS.map((kind) => (
                <option key={kind} value={kind}>
                  {t(`slotKind.${kind}`)}
                </option>
              ))}
            </select>
          </Field>
          {!out && (
            <Field label={t("common.flat")}>
              <select {...form.register("flat_id")}>
                <option value="">{t("parking.noFlat")}</option>
                {list.map((flat) => (
                  <option key={flat.id} value={flat.id}>
                    {flat.label}
                  </option>
                ))}
              </select>
            </Field>
          )}
          {slot && <Check label={t("parking.outOfUse")} {...form.register("out")} />}
          {out && <p className="hint">{t("parking.outHint")}</p>}
        </ActionForm>
      )}
    </Loaded>
  );
}
