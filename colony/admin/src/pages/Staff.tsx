import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { normalizePhone } from "../auth/phone";
import { useSociety, type Access } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { ActionsHeading, Confirm, Dialog, Empty, Loaded, PageHead, Table } from "../ui/components";
import { Check, Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";
import { Phone } from "../ui/Phone";
import { optionalPhone, required } from "../ui/schema";

const ROLES = ["admin", "manager", "accountant", "secretary", "worker", "guard"] as const;
type Member = Schemas["SocietyRoleOut"];

/** As in the backend's staff.py. */
const mayManage = (access: Access, role: Member["role"]) =>
  access.can(role === "worker" || role === "guard" ? "staff" : "admins");
type Open = { kind: "add" } | { kind: "pin" | "skills" | "remove"; member: Member } | null;

export function Staff() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const societyId = society.id;
  const path = { society_id: societyId };
  const [open, setOpen] = useState<Open>(null);
  const close = () => setOpen(null);
  const members = useQuery({
    queryKey: [societyId, "society-roles"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/society-roles", { params: { path } })),
  });
  const blocks = useQuery({
    queryKey: [societyId, "blocks"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/blocks", { params: { path } })),
  });
  const workers = useQuery({
    queryKey: [societyId, "workers"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/workers", { params: { path } })),
  });
  const categories = useQuery({
    queryKey: [societyId, "categories"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/categories", { params: { path } })),
  });
  const worker = (id: string) => workers.data?.find((w) => w.role_id === id);

  return (
    <>
      <PageHead title={t("nav.staff")}>
        {access.can("staff") && (
          <button type="button" className="primary" onClick={() => setOpen({ kind: "add" })}>
            {t("staff.add")}
          </button>
        )}
      </PageHead>
      <Loaded query={members}>
        {(list) =>
          list.length === 0 ? (
            <Empty>{t("staff.empty")}</Empty>
          ) : (
            <Table>
              <thead>
                <tr role="row">
                  <th role="columnheader">{t("common.name")}</th>
                  <th role="columnheader">{t("staff.role")}</th>
                  <th role="columnheader">{t("common.phone")}</th>
                  <th role="columnheader">{t("common.status")}</th>
                  <ActionsHeading />
                </tr>
              </thead>
              <tbody>
                {list.map((member) => {
                  const skills = worker(member.id);
                  return (
                    <tr role="row" key={member.id}>
                      <td role="cell" data-label={t("common.name")}>
                        <PersonLink id={member.user_id} name={member.name} />
                      </td>
                      <td role="cell" data-label={t("staff.role")}>
                        {t(`role.${member.role}`)}
                        {member.block_id &&
                          ` (${blocks.data?.find((b) => b.id === member.block_id)?.name ?? ""})`}
                        {skills && (
                          <span className="sub">
                            {[
                              ...(categories.data ?? [])
                                .filter((c) => skills.category_ids.includes(c.id))
                                .map((c) => c.name),
                              t("staff.openJobs", { count: skills.open_jobs }),
                            ].join(", ")}
                          </span>
                        )}
                      </td>
                      <td role="cell" data-label={t("common.phone")}>
                        <Phone number={member.phone} />
                      </td>
                      <td role="cell" data-label={t("common.status")}>
                        {t(member.has_joined ? "staff.joined" : "person.notJoined")}
                      </td>
                      <td role="cell" className="actions">
                        {mayManage(access, member.role) && (
                          <>
                            {member.role === "guard" && (
                              <button
                                type="button"
                                aria-label={`${t("staff.setPin")}: ${member.name}`}
                                onClick={() => setOpen({ kind: "pin", member })}
                              >
                                {t("staff.setPin")}
                              </button>
                            )}
                            {skills && (
                              <button
                                type="button"
                                aria-label={`${t("staff.skills")}: ${member.name}`}
                                onClick={() => setOpen({ kind: "skills", member })}
                              >
                                {t("staff.skills")}
                              </button>
                            )}
                            <button
                              type="button"
                              aria-label={`${t("common.remove")} ${member.name}`}
                              onClick={() => setOpen({ kind: "remove", member })}
                            >
                              {t("common.remove")}
                            </button>
                          </>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </Table>
          )
        }
      </Loaded>
      {open?.kind === "add" && (
        <Dialog title={t("staff.add")} onClose={close}>
          <AddStaff
            societyId={societyId}
            blocks={blocks.data ?? []}
            roles={ROLES.filter(
              (role) => mayManage(access, role) && (role !== "secretary" || !!blocks.data?.length),
            )}
            done={close}
          />
        </Dialog>
      )}
      {open?.kind === "pin" && (
        <Dialog title={`${t("staff.setPin")}: ${open.member.name}`} onClose={close}>
          <PinForm
            societyId={societyId}
            member={open.member}
            done={close}
          />
        </Dialog>
      )}
      {open?.kind === "skills" && (
        <Dialog title={`${t("staff.skills")}: ${open.member.name}`} onClose={close}>
          <Skills
            societyId={societyId}
            member={open.member}
            selected={worker(open.member.id)?.category_ids ?? []}
            categories={categories.data?.filter((c) => c.is_active) ?? []}
            done={close}
          />
        </Dialog>
      )}
      {open?.kind === "remove" && (
        <Remove societyId={societyId} member={open.member} onClose={close} />
      )}
    </>
  );
}

const staffSchema = z
  .object({
    name: required.max(120),
    role: z.enum(ROLES),
    phone: optionalPhone,
    block_id: z.string(),
    pin: z.string(),
  })
  .superRefine((v, ctx) => {
    const fail = (path: string, message: string) =>
      ctx.addIssue({ code: "custom", path: [path], message });
    if (v.role === "guard" && !/^\d{6}$/.test(v.pin)) fail("pin", "errors.badPin");
    if (v.role !== "guard" && v.phone === "") fail("phone", "errors.badPhone");
    if (v.role === "secretary" && v.block_id === "") fail("block_id", "errors.required");
  });

function AddStaff({
  societyId,
  blocks,
  roles,
  done,
}: {
  societyId: string;
  blocks: Schemas["BlockOut"][];
  roles: Member["role"][];
  done: () => void;
}) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(staffSchema),
    defaultValues: { name: "", role: "worker" as const, phone: "", block_id: "", pin: "" },
  });
  const role = useWatch({ control: form.control, name: "role" });
  const add = useAction(
    (v: z.infer<typeof staffSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/society-roles", {
          params: { path: { society_id: societyId } },
          body: {
            name: v.name,
            role: v.role,
            phone: v.phone ? normalizePhone(v.phone) : null,
            block_id: v.role === "secretary" ? v.block_id : null,
            pin: v.role === "guard" ? v.pin : null,
          },
        }),
      ),
    done,
    t("done.staffAdded"),
  );
  const errors = form.formState.errors;
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("common.add")}>
      <Field label={t("common.name")} error={errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
      <Field label={t("staff.role")}>
        <select {...form.register("role")}>
          {roles.map((r) => (
            <option key={r} value={r}>
              {t(`role.${r}`)}
            </option>
          ))}
        </select>
      </Field>
      <Field
        label={t("common.phone")}
        hint={role === "guard" ? t("common.optional") : undefined}
        error={errors.phone?.message}
      >
        <input type="tel" {...form.register("phone")} />
      </Field>
      {role === "secretary" && (
        <Field label={t("common.block")} error={errors.block_id?.message}>
          <select {...form.register("block_id")}>
            <option value="">{t("common.choose")}</option>
            {blocks.map((b) => (
              <option key={b.id} value={b.id}>
                {b.name}
              </option>
            ))}
          </select>
        </Field>
      )}
      {role === "guard" && (
        <Field label={t("staff.pin")} error={errors.pin?.message}>
          <input type="password" inputMode="numeric" autoComplete="new-password" {...form.register("pin")} />
        </Field>
      )}
    </ActionForm>
  );
}

const pinSchema = z.object({ pin: z.string().regex(/^\d{6}$/, "errors.badPin") });

function PinForm({
  societyId,
  member,
  done,
}: {
  societyId: string;
  member: Member;
  done: () => void;
}) {
  const { t } = useTranslation();
  const form = useForm({ resolver: zodResolver(pinSchema), defaultValues: { pin: "" } });
  const save = useAction(
    (body: z.infer<typeof pinSchema>) =>
      call(
        api.PUT("/api/societies/{society_id}/society-roles/{role_id}/pin", {
          params: { path: { society_id: societyId, role_id: member.id } },
          body,
        }),
      ),
    done,
    t("staff.pinSet", { name: member.name }),
  );
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => save.mutate(v))} action={save} submit={t("staff.setPin")}>
      <Field label={t("staff.pin")} error={form.formState.errors.pin?.message}>
        <input type="password" inputMode="numeric" autoComplete="new-password" {...form.register("pin")} />
      </Field>
    </ActionForm>
  );
}

function Skills({
  societyId,
  member,
  selected,
  categories,
  done,
}: {
  societyId: string;
  member: Member;
  selected: string[];
  categories: Schemas["CategoryOut"][];
  done: () => void;
}) {
  const { t } = useTranslation();
  const [ids, setIds] = useState(selected);
  const save = useAction(
    () =>
      call(
        api.PUT("/api/societies/{society_id}/workers/{role_id}/categories", {
          params: { path: { society_id: societyId, role_id: member.id } },
          body: { category_ids: ids },
        }),
      ),
    done,
    t("done.skillsSaved"),
  );
  return (
    <ActionForm
      onSubmit={(e) => {
        e.preventDefault();
        save.mutate(undefined);
      }}
      action={save}
      submit={t("common.save")}
    >
      {categories.map((category) => (
        <Check
          key={category.id}
          label={category.name}
          checked={ids.includes(category.id)}
          onChange={(e) =>
            setIds(e.target.checked ? [...ids, category.id] : ids.filter((id) => id !== category.id))
          }
        />
      ))}
    </ActionForm>
  );
}

function Remove({
  societyId,
  member,
  onClose,
}: {
  societyId: string;
  member: Member;
  onClose: () => void;
}) {
  const { t } = useTranslation();
  const remove = useAction(
    () =>
      call(
        api.DELETE("/api/societies/{society_id}/society-roles/{role_id}", {
          params: { path: { society_id: societyId, role_id: member.id } },
        }),
      ),
    onClose,
    t("done.staffRemoved"),
  );
  return (
    <Confirm
      title={t("common.removeNamed", { name: member.name })}
      body={t("staff.removeBody", { name: member.name })}
      action={t("common.remove")}
      busy={remove.isPending}
      error={remove.error}
      onConfirm={() => remove.mutate(undefined)}
      onClose={onClose}
    />
  );
}
