import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { Link, useParams } from "@tanstack/react-router";
import { useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { normalizePhone } from "../auth/phone";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Confirm, Dialog, Empty, Loaded } from "../ui/components";
import { formatDate, localDate } from "../ui/format";
import { Check, Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { phone, required } from "../ui/schema";
import { FlatForm } from "./Flats";

type Person = Schemas["OccupancyOut"];
type Vehicle = Schemas["VehicleOut"];
type Open =
  | { kind: "flat" | "person" | "vehicle" }
  | { kind: "edit" | "end"; person: Person }
  | { kind: "removeVehicle"; vehicle: Vehicle }
  | null;

export function FlatDetail() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const { flatId = "" } = useParams({ strict: false });
  const flat = useQuery({
    queryKey: [society.id, "flat", flatId],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/flats/{flat_id}", {
          params: { path: { society_id: society.id, flat_id: flatId } },
        }),
      ),
  });
  return (
    <>
      <Link to="/p/$societyId/flats" params={{ societyId: society.id }}>
        {t("common.back")}
      </Link>
      <Loaded query={flat}>{(data) => <View flat={data} societyId={society.id} />}</Loaded>
    </>
  );
}

function View({ flat, societyId }: { flat: Schemas["FlatDetail"]; societyId: string }) {
  const { t } = useTranslation();
  const [open, setOpen] = useState<Open>(null);
  const close = () => setOpen(null);
  return (
    <>
      <header className="page-head">
        <h1>
          {t("common.flat")} {flat.label}
        </h1>
        <div className="actions">
          <button type="button" onClick={() => setOpen({ kind: "flat" })}>
            {t("common.edit")}
          </button>
        </div>
      </header>
      <p className="hint">
        {[
          flat.floor != null ? `${t("flats.floor")}: ${flat.floor}` : null,
          flat.area_sqft != null ? `${t("flats.area")}: ${flat.area_sqft}` : null,
          flat.flat_type,
          flat.is_active ? null : t("common.inactive"),
        ]
          .filter(Boolean)
          .join(", ")}
      </p>

      <section className="panel">
        <header className="panel-head">
          <h2>{t("flats.people")}</h2>
          <button type="button" className="primary" onClick={() => setOpen({ kind: "person" })}>
            {t("flats.addPerson")}
          </button>
        </header>
        {flat.people.length === 0 ? (
          <Empty>{t("flats.nobody")}</Empty>
        ) : (
          <table>
            <thead>
              <tr>
                <th>{t("common.name")}</th>
                <th>{t("common.phone")}</th>
                <th>{t("flats.relation")}</th>
                <th>{t("common.status")}</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {flat.people.map((person) => (
                <tr key={person.id}>
                  <td data-label={t("common.name")}>{person.name}</td>
                  <td data-label={t("common.phone")}>{person.phone}</td>
                  <td data-label={t("flats.relation")}>
                    {t(`relation.${person.relation}`)}
                    <span className="sub">
                      {[
                        person.lives_here ? t("flats.livesHere") : null,
                        person.approves_visitors ? t("flats.approves") : null,
                      ]
                        .filter(Boolean)
                        .join(", ")}
                    </span>
                  </td>
                  <td data-label={t("common.status")}>
                    {t(`personStatus.${person.status}`)}
                    {person.ends_on && <span className="sub">{formatDate(person.ends_on)}</span>}
                  </td>
                  <td className="actions">
                    {person.status !== "ended" && (
                      <>
                        <button type="button" onClick={() => setOpen({ kind: "edit", person })}>
                          {t("common.edit")}
                        </button>
                        <button type="button" onClick={() => setOpen({ kind: "end", person })}>
                          {t("flats.endStay")}
                        </button>
                      </>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </section>

      <section className="panel">
        <header className="panel-head">
          <h2>{t("flats.vehicles")}</h2>
          <button type="button" onClick={() => setOpen({ kind: "vehicle" })}>
            {t("flats.addVehicle")}
          </button>
        </header>
        {flat.vehicles.length === 0 && <Empty>{t("flats.noVehicles")}</Empty>}
        <ul className="rows">
          {flat.vehicles.map((vehicle) => (
            <li key={vehicle.id}>
              <span>
                <strong>{vehicle.number}</strong>, {t(`vehicle.${vehicle.kind}`)}
              </span>
              <button type="button" onClick={() => setOpen({ kind: "removeVehicle", vehicle })}>
                {t("common.remove")}
              </button>
            </li>
          ))}
        </ul>
      </section>

      {open?.kind === "flat" && (
        <Dialog title={t("common.edit")} onClose={close}>
          <FlatForm societyId={societyId} blocks={[]} flat={flat} done={close} />
        </Dialog>
      )}
      {open?.kind === "person" && (
        <Dialog title={t("flats.addPerson")} onClose={close}>
          <AddPerson societyId={societyId} flatId={flat.id} done={close} />
        </Dialog>
      )}
      {open?.kind === "edit" && (
        <Dialog title={open.person.name} onClose={close}>
          <EditPerson societyId={societyId} person={open.person} done={close} />
        </Dialog>
      )}
      {open?.kind === "end" && (
        <EndStay societyId={societyId} person={open.person} onClose={close} />
      )}
      {open?.kind === "vehicle" && (
        <Dialog title={t("flats.addVehicle")} onClose={close}>
          <AddVehicle societyId={societyId} flatId={flat.id} done={close} />
        </Dialog>
      )}
      {open?.kind === "removeVehicle" && (
        <RemoveVehicle societyId={societyId} vehicle={open.vehicle} onClose={close} />
      )}
    </>
  );
}

const personSchema = z.object({
  name: required.max(120),
  phone,
  relation: z.enum(["owner", "tenant", "family"]),
  lives_here: z.boolean(),
  approves_visitors: z.boolean(),
  starts_on: z.string(),
});

function AddPerson({
  societyId,
  flatId,
  done,
}: {
  societyId: string;
  flatId: string;
  done: () => void;
}) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(personSchema),
    defaultValues: {
      name: "",
      phone: "",
      relation: "owner" as const,
      lives_here: true,
      approves_visitors: true,
      starts_on: "",
    },
  });
  const lives = useWatch({ control: form.control, name: "lives_here" });
  const add = useAction(
    (v: z.infer<typeof personSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/occupancies", {
          params: { path: { society_id: societyId } },
          body: {
            flat_id: flatId,
            name: v.name,
            phone: normalizePhone(v.phone) ?? v.phone,
            relation: v.relation,
            lives_here: v.lives_here,
            approves_visitors: v.lives_here && v.approves_visitors,
            sees_bills: v.relation !== "family",
            starts_on: v.starts_on || null,
          },
        }),
      ),
    done,
  );
  const errors = form.formState.errors;
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("common.add")}>
      <Field label={t("common.name")} error={errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
      <Field label={t("common.phone")} error={errors.phone?.message}>
        <input type="tel" {...form.register("phone")} />
      </Field>
      <Field label={t("flats.relation")}>
        <select {...form.register("relation")}>
          {(["owner", "tenant", "family"] as const).map((r) => (
            <option key={r} value={r}>
              {t(`relation.${r}`)}
            </option>
          ))}
        </select>
      </Field>
      <Check label={t("flats.livesHere")} {...form.register("lives_here")} />
      <Check label={t("flats.approves")} disabled={!lives} {...form.register("approves_visitors")} />
      <Field label={t("flats.startsOn")} hint={t("common.optional")}>
        <input type="date" {...form.register("starts_on")} />
      </Field>
    </ActionForm>
  );
}

const editSchema = personSchema.pick({ name: true, lives_here: true, approves_visitors: true });

function EditPerson({
  societyId,
  person,
  done,
}: {
  societyId: string;
  person: Person;
  done: () => void;
}) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(editSchema),
    defaultValues: {
      name: person.name,
      lives_here: person.lives_here,
      approves_visitors: person.approves_visitors,
    },
  });
  const lives = useWatch({ control: form.control, name: "lives_here" });
  const save = useAction(
    (v: z.infer<typeof editSchema>) =>
      call(
        api.PATCH("/api/societies/{society_id}/occupancies/{occupancy_id}", {
          params: { path: { society_id: societyId, occupancy_id: person.id } },
          body: { ...v, approves_visitors: v.lives_here && v.approves_visitors },
        }),
      ),
    done,
  );
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => save.mutate(v))} action={save} submit={t("common.save")}>
      <Field label={t("common.name")} error={form.formState.errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
      <Check label={t("flats.livesHere")} {...form.register("lives_here")} />
      <Check label={t("flats.approves")} disabled={!lives} {...form.register("approves_visitors")} />
    </ActionForm>
  );
}

function EndStay({
  societyId,
  person,
  onClose,
}: {
  societyId: string;
  person: Person;
  onClose: () => void;
}) {
  const { t } = useTranslation();
  const [endsOn, setEndsOn] = useState(localDate());
  const end = useAction(
    () =>
      call(
        api.POST("/api/societies/{society_id}/occupancies/{occupancy_id}/end", {
          params: { path: { society_id: societyId, occupancy_id: person.id } },
          body: { ends_on: endsOn || null },
        }),
      ),
    onClose,
  );
  return (
    <Dialog title={t("flats.endStay")} onClose={onClose}>
      <ActionForm
        onSubmit={(e) => {
          e.preventDefault();
          end.mutate(undefined);
        }}
        action={end}
        submit={t("flats.endStay")}
      >
        <p>{t("flats.endBody", { name: person.name })}</p>
        <Field label={t("flats.endsOn")}>
          <input type="date" value={endsOn} onChange={(e) => setEndsOn(e.target.value)} />
        </Field>
      </ActionForm>
    </Dialog>
  );
}

const vehicleSchema = z.object({
  number: z.string().trim().min(4, "errors.required").max(20),
  kind: z.enum(["two_wheeler", "car", "other"]),
});

function AddVehicle({
  societyId,
  flatId,
  done,
}: {
  societyId: string;
  flatId: string;
  done: () => void;
}) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(vehicleSchema),
    defaultValues: { number: "", kind: "car" as const },
  });
  const add = useAction(
    (v: z.infer<typeof vehicleSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/vehicles", {
          params: { path: { society_id: societyId } },
          body: { flat_id: flatId, ...v },
        }),
      ),
    done,
  );
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("common.add")}>
      <Field label={t("flats.vehicleNumber")} error={form.formState.errors.number?.message}>
        <input autoCapitalize="characters" {...form.register("number")} />
      </Field>
      <Field label={t("gate.type")}>
        <select {...form.register("kind")}>
          {(["two_wheeler", "car", "other"] as const).map((k) => (
            <option key={k} value={k}>
              {t(`vehicle.${k}`)}
            </option>
          ))}
        </select>
      </Field>
    </ActionForm>
  );
}

function RemoveVehicle({
  societyId,
  vehicle,
  onClose,
}: {
  societyId: string;
  vehicle: Vehicle;
  onClose: () => void;
}) {
  const { t } = useTranslation();
  const remove = useAction(
    () =>
      call(
        api.DELETE("/api/societies/{society_id}/vehicles/{vehicle_id}", {
          params: { path: { society_id: societyId, vehicle_id: vehicle.id } },
        }),
      ),
    onClose,
  );
  return (
    <Confirm
      title={t("common.remove")}
      body={t("flats.removeVehicle", { number: vehicle.number })}
      action={t("common.remove")}
      busy={remove.isPending}
      error={remove.error}
      onConfirm={() => remove.mutate(undefined)}
      onClose={onClose}
    />
  );
}
