import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { Link, useParams } from "@tanstack/react-router";
import { useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { normalizePhone } from "../auth/phone";
import { useMe } from "../shell/me";
import { ActionForm } from "../ui/ActionForm";
import { Confirm, Dialog, Empty, Loaded, PageHead } from "../ui/components";
import { Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { rupees } from "../ui/money";
import { phone, required, textOrNull } from "../ui/schema";

type Numbers = Schemas["PropertyNumbers"];
type BuilderLink =
  | "/p/$societyId/today"
  | "/p/$societyId/gate"
  | "/p/$societyId/requests"
  | "/p/$societyId/dues";

export function Properties() {
  const { t } = useTranslation();
  const me = useMe();
  return (
    <>
      <PageHead title={t("nav.properties")} />
      {me.organizations.map((organization) => (
        <Organization key={organization.id} organization={organization} />
      ))}
      {me.organizations.length === 0 && <Empty>{t("home.notAllowed")}</Empty>}
    </>
  );
}

function Organization({ organization }: { organization: Schemas["MeOrganization"] }) {
  const { t } = useTranslation();
  const owner = organization.role === "owner";
  const [adding, setAdding] = useState(false);
  const [handing, setHanding] = useState<Numbers | null>(null);
  const numbers = useQuery({
    queryKey: ["organization", organization.id, "dashboard"],
    queryFn: () =>
      call(
        api.GET("/api/organizations/{organization_id}/dashboard", {
          params: { path: { organization_id: organization.id } },
        }),
      ),
  });
  return (
    <section className="panel">
      <header className="panel-head">
        <h2>{organization.name}</h2>
        {owner && (
          <div className="actions">
            <Link
              to="/builder/$organizationId/members"
              params={{ organizationId: organization.id }}
            >
              {t("builder.members")}
            </Link>
            <button type="button" className="primary" onClick={() => setAdding(true)}>
              {t("builder.add")}
            </button>
          </div>
        )}
      </header>
      {!owner && <p className="hint">{t("builder.viewOnly")}</p>}
      <Loaded query={numbers}>
        {(list) =>
          list.length === 0 ? (
            <Empty>{t("builder.empty")}</Empty>
          ) : (
            <NumbersTable list={list} onHandOver={owner ? setHanding : undefined} />
          )
        }
      </Loaded>
      {handing && <HandOver property={handing} onClose={() => setHanding(null)} />}
      {adding && (
        <Dialog title={t("builder.add")} onClose={() => setAdding(false)}>
          <AddProperty organizationId={organization.id} done={() => setAdding(false)} />
        </Dialog>
      )}
    </section>
  );
}

/** Each number links to the page that explains it. A viewer sees the numbers only. */
function NumbersTable({
  list,
  onHandOver,
}: {
  list: Numbers[];
  onHandOver?: (property: Numbers) => void;
}) {
  const { t } = useTranslation();
  const owner = onHandOver !== undefined;
  const cell = (to: BuilderLink, property: Numbers, text: string) =>
    owner ? (
      <Link to={to} params={{ societyId: property.society_id }}>
        {text}
      </Link>
    ) : (
      <span>{text}</span>
    );
  return (
    <table>
      <thead>
        <tr>
          <th>{t("nav.property")}</th>
          <th>{t("builder.onApp")}</th>
          <th>{t("builder.gateToday")}</th>
          <th>{t("nav.requests")}</th>
          <th className="money">{t("builder.collected")}</th>
          <th className="money">{t("nav.dues")}</th>
          {owner && <th />}
        </tr>
      </thead>
      <tbody>
        {list.map((p) => (
          <tr key={p.society_id}>
            <td data-label={t("nav.property")}>
              <strong>{cell("/p/$societyId/today", p, p.name)}</strong>
              {p.city && <span className="sub">{p.city}</span>}
            </td>
            <td data-label={t("builder.onApp")}>
              {t("builder.ofFlats", { count: p.flats_on_app, total: p.flats })}
            </td>
            <td data-label={t("builder.gateToday")}>
              {cell("/p/$societyId/gate", p, t("builder.entries", { number: p.entries_today }))}
              {p.flagged_today > 0 && (
                <span className="sub">
                  <span className="chip flag">
                    {t("builder.toCheck", { number: p.flagged_today })}
                  </span>
                </span>
              )}
            </td>
            <td data-label={t("nav.requests")}>
              {cell("/p/$societyId/requests", p, t("builder.openRequests", { number: p.open_requests }))}
              {p.overdue_requests > 0 && (
                <span className="sub">
                  <span className="chip late">
                    {t("builder.late", { number: p.overdue_requests })}
                  </span>
                </span>
              )}
            </td>
            <td data-label={t("builder.collected")} className="money">
              <span>{rupees(p.collected_this_month_paise)}</span>
            </td>
            <td data-label={t("nav.dues")} className="money">
              {cell("/p/$societyId/dues", p, rupees(p.due_paise))}
              {p.overdue_flats > 0 && (
                <span className="sub">{t("builder.lateFlats", { number: p.overdue_flats })}</span>
              )}
            </td>
            {owner && (
              <td className="actions">
                <button type="button" onClick={() => onHandOver(p)}>
                  {t("builder.handOver")}
                </button>
              </td>
            )}
          </tr>
        ))}
      </tbody>
    </table>
  );
}

const handOverSchema = z.object({ admin_name: required.max(120), admin_phone: phone, confirm: required });

/** Gives the property to its residents. It cannot be taken back, so the name must be typed. */
function HandOver({ property, onClose }: { property: Numbers; onClose: () => void }) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(handOverSchema),
    defaultValues: { admin_name: "", admin_phone: "", confirm: "" },
  });
  const errors = form.formState.errors;
  const save = useAction(
    (v: z.infer<typeof handOverSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/handover", {
          params: { path: { society_id: property.society_id } },
          body: {
            admin_name: v.admin_name,
            admin_phone: normalizePhone(v.admin_phone) ?? v.admin_phone,
            confirm_name: v.confirm,
          },
        }),
      ),
    onClose,
  );
  return (
    <Dialog title={t("builder.handOverTitle", { name: property.name })} onClose={onClose}>
      <p>{t("builder.handOverBody")}</p>
      <p>{t("builder.handOverJoin")}</p>
      <ActionForm
        onSubmit={form.handleSubmit((v) => save.mutate(v))}
        action={save}
        submit={t("builder.handOver")}
      >
        <Field label={t("builder.newAdmin")} error={errors.admin_name?.message}>
          <input {...form.register("admin_name")} />
        </Field>
        <Field label={t("common.phone")} error={errors.admin_phone?.message}>
          <input type="tel" {...form.register("admin_phone")} />
        </Field>
        <Field
          label={t("builder.typeName", { name: property.name })}
          error={errors.confirm?.message}
        >
          <input autoComplete="off" {...form.register("confirm")} />
        </Field>
      </ActionForm>
    </Dialog>
  );
}

const propertySchema = z.object({
  name: required.max(120),
  address: z.string(),
  city: z.string(),
  state: z.string(),
  pincode: z.string().regex(/^(\d{6})?$/, "errors.badPincode"),
});

function AddProperty({ organizationId, done }: { organizationId: string; done: () => void }) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(propertySchema),
    defaultValues: { name: "", address: "", city: "", state: "", pincode: "" },
  });
  const add = useAction(
    (v: z.infer<typeof propertySchema>) =>
      call(
        api.POST("/api/organizations/{organization_id}/societies", {
          params: { path: { organization_id: organizationId } },
          body: {
            name: v.name,
            address: textOrNull(v.address),
            city: textOrNull(v.city),
            state: textOrNull(v.state),
            pincode: textOrNull(v.pincode),
          },
        }),
      ),
    done,
  );
  const errors = form.formState.errors;
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("builder.add")}>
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
    </ActionForm>
  );
}

type Member = Schemas["OrgMemberOut"];

export function Members() {
  const { t } = useTranslation();
  const { organizationId = "" } = useParams({ strict: false });
  const params = { path: { organization_id: organizationId } };
  const [open, setOpen] = useState<{ remove?: Member } | null>(null);
  const close = () => setOpen(null);
  const members = useQuery({
    queryKey: ["organization", organizationId, "members"],
    queryFn: () => call(api.GET("/api/organizations/{organization_id}/members", { params })),
  });
  return (
    <>
      <Link to="/builder">{t("common.back")}</Link>
      <PageHead title={t("builder.members")}>
        <button type="button" className="primary" onClick={() => setOpen({})}>
          {t("builder.addMember")}
        </button>
      </PageHead>
      <Loaded query={members}>
        {(list) => (
          <ul className="rows panel">
            {list
              .filter((member) => member.status !== "removed")
              .map((member) => (
                <li key={member.id}>
                  <span>
                    <strong>{member.phone}</strong>
                    <span className="sub">
                      {t(`orgRole.${member.role}`)}. {t(`personStatus.${member.status}`)}
                    </span>
                  </span>
                  <button type="button" onClick={() => setOpen({ remove: member })}>
                    {t("common.remove")}
                  </button>
                </li>
              ))}
          </ul>
        )}
      </Loaded>
      {open && !open.remove && (
        <Dialog title={t("builder.addMember")} onClose={close}>
          <AddMember organizationId={organizationId} done={close} />
        </Dialog>
      )}
      {open?.remove && (
        <RemoveMember organizationId={organizationId} member={open.remove} onClose={close} />
      )}
    </>
  );
}

const memberSchema = z.object({ phone, role: z.enum(["owner", "viewer"]) });

function AddMember({ organizationId, done }: { organizationId: string; done: () => void }) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(memberSchema),
    defaultValues: { phone: "", role: "viewer" as const },
  });
  const add = useAction(
    (v: z.infer<typeof memberSchema>) =>
      call(
        api.POST("/api/organizations/{organization_id}/members", {
          params: { path: { organization_id: organizationId } },
          body: { phone: normalizePhone(v.phone) ?? v.phone, role: v.role },
        }),
      ),
    done,
  );
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("common.add")}>
      <Field label={t("common.phone")} error={form.formState.errors.phone?.message}>
        <input type="tel" {...form.register("phone")} />
      </Field>
      <Field label={t("staff.role")}>
        <select {...form.register("role")}>
          {(["viewer", "owner"] as const).map((role) => (
            <option key={role} value={role}>
              {t(`orgRole.${role}`)}
            </option>
          ))}
        </select>
      </Field>
    </ActionForm>
  );
}

function RemoveMember({
  organizationId,
  member,
  onClose,
}: {
  organizationId: string;
  member: Member;
  onClose: () => void;
}) {
  const { t } = useTranslation();
  const remove = useAction(
    () =>
      call(
        api.DELETE("/api/organizations/{organization_id}/members/{member_id}", {
          params: { path: { organization_id: organizationId, member_id: member.id } },
        }),
      ),
    onClose,
  );
  return (
    <Confirm
      title={t("common.remove")}
      body={t("builder.removeBody", { phone: member.phone })}
      action={t("common.remove")}
      busy={remove.isPending}
      error={remove.error}
      onConfirm={() => remove.mutate(undefined)}
      onClose={onClose}
    />
  );
}
