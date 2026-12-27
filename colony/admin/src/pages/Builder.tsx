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
import { phone, required, textOrNull } from "../ui/schema";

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
  const societies = useQuery({
    queryKey: ["organization", organization.id, "societies"],
    queryFn: () =>
      call(
        api.GET("/api/organizations/{organization_id}/societies", {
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
      <Loaded query={societies}>
        {(list) =>
          list.length === 0 ? (
            <Empty>{t("builder.empty")}</Empty>
          ) : (
            <ul className="rows">
              {list.map((society) => (
                <li key={society.id}>
                  <span>
                    <strong>{society.name}</strong>
                    <span className="sub">
                      {[society.address, society.city, society.pincode].filter(Boolean).join(", ")}
                    </span>
                  </span>
                  {owner && (
                    <Link to="/p/$societyId/today" params={{ societyId: society.id }}>
                      {t("builder.open")}
                    </Link>
                  )}
                </li>
              ))}
            </ul>
          )
        }
      </Loaded>
      {adding && (
        <Dialog title={t("builder.add")} onClose={() => setAdding(false)}>
          <AddProperty organizationId={organization.id} done={() => setAdding(false)} />
        </Dialog>
      )}
    </section>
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
