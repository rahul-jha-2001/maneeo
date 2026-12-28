import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { Link, useParams } from "@tanstack/react-router";
import { type ReactNode, useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { normalizePhone } from "../auth/phone";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { BackLink } from "../ui/BackLink";
import { ActionsHeading, Confirm, Dialog, Empty, Loaded, PageHead, Table } from "../ui/components";
import { formatDate, localDate } from "../ui/format";
import { Check, Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";
import { Phone } from "../ui/Phone";
import { optionalPhone, required } from "../ui/schema";
import { FlatForm } from "./Flats";

type Person = Schemas["FlatUserOut"];
const HOME = ["owner", "tenant", "family"] as const;
const HELP = ["maid", "cook", "driver", "nanny", "gardener", "helper"] as const;
const isHome = (relation: string) => (HOME as readonly string[]).includes(relation);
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
      <BackLink to="/p/$societyId/flats" params={{ societyId: society.id }}>
        {t("common.back")}
      </BackLink>
      <Loaded query={flat}>{(data) => <View flat={data} societyId={society.id} />}</Loaded>
    </>
  );
}

function View({ flat, societyId }: { flat: Schemas["FlatDetail"]; societyId: string }) {
  const { t } = useTranslation();
  const { access } = useSociety();
  const canEdit = access.can("people");
  const [open, setOpen] = useState<Open>(null);
  const close = () => setOpen(null);
  const home = flat.people.filter((p) => isHome(p.relation));
  const help = flat.people.filter((p) => !isHome(p.relation));
  return (
    <>
      <PageHead title={`${t("common.flat")} ${flat.label}`}>
        {canEdit && (
          <button type="button" onClick={() => setOpen({ kind: "flat" })}>
            {t("common.edit")}
          </button>
        )}
        {access.can("money") && (
          <Link to="/p/$societyId/dues/$flatId" params={{ societyId, flatId: flat.id }}>
            {t("money.seeDues")}
          </Link>
        )}
      </PageHead>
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
          <h2>{t("flats.home")}</h2>
          {canEdit && (
            <button type="button" className="primary" onClick={() => setOpen({ kind: "person" })}>
              {t("flats.addPerson")}
            </button>
          )}
        </header>
        {home.length === 0 ? (
          <Empty>{t("flats.nobody")}</Empty>
        ) : (
          <People
            people={home}
            actions={
              canEdit
                ? (person) => (
                    <>
                      <button
                        type="button"
                        aria-label={`${t("common.edit")} ${person.name}`}
                        onClick={() => setOpen({ kind: "edit", person })}
                      >
                        {t("common.edit")}
                      </button>
                      <button
                        type="button"
                        aria-label={`${t("flats.endStay")}: ${person.name}`}
                        onClick={() => setOpen({ kind: "end", person })}
                      >
                        {t("flats.endStay")}
                      </button>
                    </>
                  )
                : undefined
            }
          />
        )}
      </section>

      {help.length > 0 && (
        <section className="panel">
          <h2>{t("flats.help")}</h2>
          <People people={help} />
        </section>
      )}

      <div className="columns">
        <section className="panel">
          <header className="panel-head">
            <h2>{t("flats.vehicles")}</h2>
            {canEdit && (
              <button type="button" onClick={() => setOpen({ kind: "vehicle" })}>
                {t("flats.addVehicle")}
              </button>
            )}
          </header>
          {flat.vehicles.length === 0 && <Empty>{t("flats.noVehicles")}</Empty>}
          <ul className="rows">
            {flat.vehicles.map((vehicle) => (
              <li key={vehicle.id}>
                <span>
                  <strong>{vehicle.number}</strong>, {t(`vehicle.${vehicle.kind}`)}
                </span>
                {canEdit && (
                  <button
                    type="button"
                    aria-label={`${t("common.remove")} ${vehicle.number}`}
                    onClick={() => setOpen({ kind: "removeVehicle", vehicle })}
                  >
                    {t("common.remove")}
                  </button>
                )}
              </li>
            ))}
          </ul>
        </section>

        <section className="panel">
          <header className="panel-head">
            <h2>{t("nav.parking")}</h2>
            {canEdit && (
              <Link to="/p/$societyId/parking" params={{ societyId }}>
                {t("common.edit")}
              </Link>
            )}
          </header>
          {flat.parking.length === 0 && <Empty>{t("parking.empty")}</Empty>}
          <ul className="rows">
            {flat.parking.map((slot) => (
              <li key={slot.id}>
                <span>
                  <strong>{slot.number}</strong>, {t(`slotKind.${slot.kind}`)}
                </span>
              </li>
            ))}
          </ul>
        </section>
      </div>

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

function People({
  people,
  actions,
}: {
  people: Person[];
  actions?: (person: Person) => ReactNode;
}) {
  const { t } = useTranslation();
  return (
    <Table>
      <thead>
        <tr role="row">
          <th role="columnheader">{t("common.name")}</th>
          <th role="columnheader">{t("common.phone")}</th>
          <th role="columnheader">{t("flats.relation")}</th>
          <th role="columnheader">{t("common.status")}</th>
          {actions && <ActionsHeading />}
        </tr>
      </thead>
      <tbody>
        {people.map((person) => (
          <tr role="row" key={person.id}>
            <td role="cell" data-label={t("common.name")}>
              <PersonLink id={person.user_id} name={person.name} />
              {!person.has_joined && <span className="sub">{t("person.notJoined")}</span>}
            </td>
            <td role="cell" data-label={t("common.phone")}>
              <Phone number={person.phone} />
            </td>
            <td role="cell" data-label={t("flats.relation")}>
              {t(`relation.${person.relation}`)}
              <span className="sub">
                {[
                  person.lives_here ? t("flats.livesHere") : null,
                  person.approves_visitors ? t("flats.approves") : null,
                  person.pays_bills ? t("flats.paysBills") : null,
                ]
                  .filter(Boolean)
                  .join(", ")}
              </span>
            </td>
            <td role="cell" data-label={t("common.status")}>
              {t(`personStatus.${person.status}`)}
              {person.ends_on && <span className="sub">{formatDate(person.ends_on)}</span>}
            </td>
            {actions && (
              <td role="cell" className="actions">{person.status !== "ended" && actions(person)}</td>
            )}
          </tr>
        ))}
      </tbody>
    </Table>
  );
}

const personSchema = z
  .object({
    name: required.max(120),
    phone: optionalPhone,
    relation: z.enum([...HOME, ...HELP]),
    lives_here: z.boolean(),
    approves_visitors: z.boolean(),
    pays_bills: z.boolean(),
    starts_on: z.string(),
  })
  .refine((v) => !isHome(v.relation) || v.phone !== "", {
    path: ["phone"],
    message: "errors.badPhone",
  });

/** Someone whose home it is, or household help, who get a gate code through daily help. */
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
  const form = useForm<z.infer<typeof personSchema>>({
    resolver: zodResolver(personSchema),
    defaultValues: {
      name: "",
      phone: "",
      relation: "owner",
      lives_here: true,
      approves_visitors: true,
      pays_bills: true,
      starts_on: "",
    },
  });
  const lives = useWatch({ control: form.control, name: "lives_here" });
  const relation = useWatch({ control: form.control, name: "relation" });
  const home = isHome(relation);
  const path = { society_id: societyId };
  const add = useAction(async (v: z.infer<typeof personSchema>) => {
    const phone = v.phone ? (normalizePhone(v.phone) ?? v.phone) : null;
    if (v.relation === "owner" || v.relation === "tenant" || v.relation === "family") {
      await call(
        api.POST("/api/societies/{society_id}/flat-users", {
          params: { path },
          body: {
            flat_id: flatId,
            name: v.name,
            phone: phone ?? "",
            relation: v.relation,
            lives_here: v.lives_here,
            approves_visitors: v.lives_here && v.approves_visitors,
            sees_bills: v.relation !== "family",
            pays_bills: v.relation !== "family" && v.pays_bills,
            starts_on: v.starts_on || null,
          },
        }),
      );
    } else {
      await call(
        api.POST("/api/societies/{society_id}/daily-help", {
          params: { path },
          body: { name: v.name, phone, relation: v.relation, flat_ids: [flatId] },
        }),
      );
    }
  }, done, t("done.personAdded"));
  const errors = form.formState.errors;
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("common.add")}>
      <Field label={t("common.name")} error={errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
      <Field
        label={t("common.phone")}
        hint={home ? undefined : t("common.optional")}
        error={errors.phone?.message}
      >
        <input type="tel" {...form.register("phone")} />
      </Field>
      <Field label={t("flats.relation")}>
        <select {...form.register("relation")}>
          {[...HOME, ...HELP].map((r) => (
            <option key={r} value={r}>
              {t(`relation.${r}`)}
            </option>
          ))}
        </select>
      </Field>
      {home && (
        <>
          <Check label={t("flats.livesHere")} {...form.register("lives_here")} />
          <Check label={t("flats.approves")} disabled={!lives} {...form.register("approves_visitors")} />
          {relation !== "family" && (
            <Check label={t("flats.paysBills")} {...form.register("pays_bills")} />
          )}
          <Field label={t("flats.startsOn")} hint={t("common.optional")}>
            <input type="date" {...form.register("starts_on")} />
          </Field>
        </>
      )}
    </ActionForm>
  );
}

const editSchema = z.object({
  lives_here: z.boolean(),
  approves_visitors: z.boolean(),
  pays_bills: z.boolean(),
});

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
      lives_here: person.lives_here,
      approves_visitors: person.approves_visitors,
      pays_bills: person.pays_bills,
    },
  });
  const lives = useWatch({ control: form.control, name: "lives_here" });
  const save = useAction(
    (v: z.infer<typeof editSchema>) =>
      call(
        api.PATCH("/api/societies/{society_id}/flat-users/{flat_user_id}", {
          params: { path: { society_id: societyId, flat_user_id: person.id } },
          body: { ...v, approves_visitors: v.lives_here && v.approves_visitors },
        }),
      ),
    done,
    t("done.personSaved"),
  );
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => save.mutate(v))} action={save} submit={t("common.save")}>
      <Check label={t("flats.livesHere")} {...form.register("lives_here")} />
      <Check label={t("flats.approves")} disabled={!lives} {...form.register("approves_visitors")} />
      {person.sees_bills && <Check label={t("flats.paysBills")} {...form.register("pays_bills")} />}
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
        api.POST("/api/societies/{society_id}/flat-users/{flat_user_id}/end", {
          params: { path: { society_id: societyId, flat_user_id: person.id } },
          body: { ends_on: endsOn || null },
        }),
      ),
    onClose,
    t("done.stayEnded"),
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
        danger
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
    t("done.vehicleAdded"),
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
    t("done.vehicleRemoved"),
  );
  return (
    <Confirm
      title={t("common.removeNamed", { name: vehicle.number })}
      body={t("flats.removeVehicle", { number: vehicle.number })}
      action={t("common.remove")}
      busy={remove.isPending}
      error={remove.error}
      onConfirm={() => remove.mutate(undefined)}
      onClose={onClose}
    />
  );
}
