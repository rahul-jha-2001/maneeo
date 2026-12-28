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
import { pagesFor } from "../shell/menu";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { BackLink } from "../ui/BackLink";
import { Dialog, Loaded, PageHead } from "../ui/components";
import { formatDate } from "../ui/format";
import { Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { Phone } from "../ui/Phone";
import { optionalPhone, phone, required } from "../ui/schema";

type Details = Schemas["PersonOut"];

/** One person in one society. The API sends only what the viewer may see. */
export function Person() {
  const { society } = useSociety();
  const { userId = "" } = useParams({ strict: false });
  const query = useQuery({
    queryKey: [society.id, "person", userId],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/people/{user_id}", {
          params: { path: { society_id: society.id, user_id: userId } },
        }),
      ),
  });
  const { t } = useTranslation();
  const { access } = useSociety();
  const data = query.data;
  // Where to go when this was the first page: the list they are most likely on.
  const staff = data && data.roles.length > 0 && data.flats.length === 0;
  const open = pagesFor(access).map((p) => p.page);
  const list = staff && open.includes("staff") ? "staff" : open.includes("flats") ? "flats" : "requests";
  return (
    <>
      <BackLink anywhere to={`/p/$societyId/${list}`} params={{ societyId: society.id }}>
        {t("common.goBack")}
      </BackLink>
      <Loaded query={query}>{(person) => <View person={person} />}</Loaded>
    </>
  );
}

function View({ person }: { person: Details }) {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const societyId = society.id;
  const [editing, setEditing] = useState(false);
  const since = (from: string, to: string | null) => (
    <span className="sub">
      {t("person.from", { on: formatDate(from) })}
      {to && `, ${t("person.to", { on: formatDate(to) })}`}
    </span>
  );
  const ended = (to: string | null) =>
    to && (
      <>
        {" "}
        <span className="chip">{t("person.ended")}</span>
      </>
    );
  return (
    <>
      <PageHead title={person.name}>
        {person.can_edit && (
          <button type="button" onClick={() => setEditing(true)}>
            {t("common.edit")}
          </button>
        )}
      </PageHead>
      {person.phone && (
        <p>
          <Phone number={person.phone} />
        </p>
      )}
      {!person.has_joined && <p className="hint">{t("person.notJoined")}</p>}

      {person.flats.length > 0 && (
        <section className="panel">
          <h2>{t("person.flats")}</h2>
          <ul className="rows">
            {person.flats.map((flat) => (
              <li key={flat.flat_user_id}>
                <span>
                  <strong>
                    {access.can("see_people") ? (
                      <Link
                        to="/p/$societyId/flats/$flatId"
                        params={{ societyId, flatId: flat.flat_id }}
                      >
                        {flat.label}
                      </Link>
                    ) : (
                      flat.label
                    )}
                  </strong>
                  {ended(flat.ends_on)}
                  <span className="sub">
                    {[
                      t(`relation.${flat.relation}`),
                      flat.lives_here ? t("flats.livesHere") : null,
                      flat.pays_bills ? t("flats.paysBills") : null,
                    ]
                      .filter(Boolean)
                      .join(", ")}
                  </span>
                  {since(flat.starts_on, flat.ends_on)}
                </span>
                {access.can("money") && (
                  <Link
                    to="/p/$societyId/dues/$flatId"
                    params={{ societyId, flatId: flat.flat_id }}
                    aria-label={`${t("money.seeDues")}: ${flat.label}`}
                  >
                    {t("money.seeDues")}
                  </Link>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}

      {person.roles.length > 0 && (
        <section className="panel">
          <h2>{t("person.roles")}</h2>
          <ul className="rows">
            {person.roles.map((role) => (
              <li key={role.role_id}>
                <span>
                  <strong>{t(`role.${role.role}`)}</strong>
                  {role.block && ` (${role.block})`}
                  {ended(role.ends_on)}
                  {since(role.starts_on, role.ends_on)}
                </span>
              </li>
            ))}
          </ul>
        </section>
      )}

      {person.attendance && (
        <section className="panel">
          <h2>{t("nav.attendance")}</h2>
          <p>{t("attendance.thisMonth", { count: person.attendance.days_came })}</p>
        </section>
      )}

      {person.gate_code && (
        <section className="panel">
          <h2>{t("help.code")}</h2>
          <p className="code">
            <strong>{person.gate_code.code}</strong>
            {!person.gate_code.is_active && `, ${t("common.inactive")}`}
          </p>
        </section>
      )}

      {person.requests.length > 0 && (
        <section className="panel">
          <h2>{t("nav.requests")}</h2>
          <ul className="rows">
            {person.requests.map((request) => (
              <li key={request.id}>
                <span>
                  <Link
                    to="/p/$societyId/requests/$requestId"
                    params={{ societyId, requestId: request.id }}
                  >
                    #{request.number} {request.title}
                  </Link>
                  <span className="sub">
                    {t(`person.part.${request.part}`)}, {formatDate(request.created_at)}
                  </span>
                </span>
                <span className={`chip status-${request.status}`}>
                  {t(`requestStatus.${request.status}`)}
                </span>
              </li>
            ))}
          </ul>
        </section>
      )}

      {editing && (
        <Dialog title={t("common.edit")} onClose={() => setEditing(false)}>
          <Edit person={person} done={() => setEditing(false)} />
        </Dialog>
      )}
    </>
  );
}

function Edit({ person, done }: { person: Details; done: () => void }) {
  const { t } = useTranslation();
  const { society } = useSociety();
  // A number can be changed but not taken away.
  const schema = z.object({ name: required.max(120), phone: person.phone ? phone : optionalPhone });
  const form = useForm({
    resolver: zodResolver(schema),
    defaultValues: { name: person.name, phone: person.phone ?? "" },
  });
  const save = useAction(
    (v: z.infer<typeof schema>) =>
      call(
        api.PATCH("/api/societies/{society_id}/people/{user_id}", {
          params: { path: { society_id: society.id, user_id: person.id } },
          body: { name: v.name, phone: v.phone ? normalizePhone(v.phone) : null },
        }),
      ),
    done,
    t("done.personSaved"),
  );
  const errors = form.formState.errors;
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => save.mutate(v))} action={save} submit={t("common.save")}>
      <Field label={t("common.name")} error={errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
      <Field label={t("common.phone")} error={errors.phone?.message}>
        <input type="tel" {...form.register("phone")} />
      </Field>
    </ActionForm>
  );
}
