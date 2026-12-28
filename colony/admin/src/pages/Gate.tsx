import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { Link, useNavigate, useSearch } from "@tanstack/react-router";
import { Fragment, useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import { saveBlob } from "../api/files";
import type { Schemas } from "../api/types";
import { looksLikePhone } from "../auth/phone";
import { useSociety } from "../shell/society";
import { Flags, Loaded, LoadedPages, PageHead, Table } from "../ui/components";
import { errorText } from "../ui/errors";
import { endOfDay, formatDate, formatDateTime, formatTime, localDate, startOfDay } from "../ui/format";
import { Check, Field, FormError, SubmitButton } from "../ui/form";
import { useAction, usePaged } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";

const KINDS = ["guest", "delivery", "cab", "service", "daily_help"] as const;

export interface GateSearch {
  from?: string;
  to?: string;
  flat?: string;
  kind?: Schemas["RegisterRow"]["kind"];
  flagged?: boolean;
}

export function Gate() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const societyId = society.id;
  const path = { society_id: societyId };
  const search: GateSearch = useSearch({ strict: false });
  const navigate = useNavigate();
  // The search text holds people's names, so it stays out of the page address.
  const [q, setQ] = useState("");
  const [phoneTyped, setPhoneTyped] = useState(false);
  const set = (next: GateSearch) =>
    void navigate({
      to: "/p/$societyId/gate",
      params: { societyId },
      search: { ...search, ...next },
      replace: true,
    });

  const flats = useQuery({
    queryKey: [societyId, "flats", "all"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/flats", { params: { path } })),
  });
  const query = usePaged(
    [societyId, "register", search, q],
    (before) =>
      call(
        api.GET("/api/societies/{society_id}/register", {
          params: {
            path,
            query: {
              start: search.from ? startOfDay(search.from) : undefined,
              end: search.to ? endOfDay(search.to) : undefined,
              before,
              flat_id: search.flat,
              kind: search.kind,
              flagged: search.flagged,
              q: q || undefined,
            },
          },
        }),
      ),
  );

  return (
    <>
      <PageHead title={t("nav.gate")} />
      <form
        className="filters"
        onSubmit={(event) => {
          event.preventDefault();
          const text = String(new FormData(event.currentTarget).get("q") ?? "").trim();
          const isPhone = looksLikePhone(text);
          setPhoneTyped(isPhone);
          if (!isPhone) setQ(text);
        }}
      >
        <Field label={t("common.from")}>
          <input type="date" value={search.from ?? ""} onChange={(e) => set({ from: e.target.value || undefined })} />
        </Field>
        <Field label={t("common.to")}>
          <input type="date" value={search.to ?? ""} onChange={(e) => set({ to: e.target.value || undefined })} />
        </Field>
        <Field label={t("common.flat")}>
          <select value={search.flat ?? ""} onChange={(e) => set({ flat: e.target.value || undefined })}>
            <option value="">{t("common.all")}</option>
            {flats.data?.map((flat) => (
              <option key={flat.id} value={flat.id}>
                {flat.label}
              </option>
            ))}
          </select>
        </Field>
        <Field label={t("gate.type")}>
          <select
            value={search.kind ?? ""}
            onChange={(e) => set({ kind: (e.target.value || undefined) as GateSearch["kind"] })}
          >
            <option value="">{t("common.all")}</option>
            {KINDS.map((kind) => (
              <option key={kind} value={kind}>
                {t(`kind.${kind}`)}
              </option>
            ))}
          </select>
        </Field>
        <Field label={t("gate.search")} error={phoneTyped ? "common.noPhone" : undefined}>
          <input type="search" name="q" maxLength={60} />
        </Field>
        <button type="submit">{t("common.search")}</button>
        <Check
          label={t("gate.flaggedOnly")}
          checked={search.flagged ?? false}
          onChange={(e) => set({ flagged: e.target.checked || undefined })}
        />
      </form>
      <LoadedPages query={query} empty={t("gate.empty")}>
        {(rows) => <Register rows={rows} societyId={societyId} />}
      </LoadedPages>
      <Gaps societyId={societyId} />
      <Export societyId={societyId} />
    </>
  );
}

export function Register({ rows, societyId }: { rows: Schemas["RegisterRow"][]; societyId: string }) {
  const { t } = useTranslation();
  const days: [string, Schemas["RegisterRow"][]][] = [];
  for (const row of rows) {
    const day = formatDate(row.arrived_at);
    const last = days[days.length - 1];
    if (last?.[0] === day) last[1].push(row);
    else days.push([day, [row]]);
  }
  return (
    <Table className="ledger">
      <thead>
        <tr role="row">
          <th role="columnheader">{t("gate.arrived")}</th>
          <th role="columnheader">{t("gate.visitor")}</th>
          <th role="columnheader">{t("gate.vehicle")}</th>
          <th role="columnheader">{t("common.flat")}</th>
          <th role="columnheader">{t("common.status")}</th>
          <th role="columnheader">{t("gate.left")}</th>
          <th role="columnheader">{t("gate.guard")}</th>
        </tr>
      </thead>
      {days.map(([day, entries]) => (
        <tbody key={day}>
          <tr role="row" className="day">
            <th colSpan={7} scope="rowgroup">
              {day}
            </th>
          </tr>
          {entries.map((row) => (
            <Fragment key={row.id}>
              <tr role="row" className={row.flags.length ? "flagged" : undefined}>
                <td role="cell" data-label={t("gate.arrived")} className="time">
                  <Link to="/p/$societyId/gate/$visitId" params={{ societyId, visitId: row.id }}>
                    {formatTime(row.arrived_at)}
                  </Link>
                </td>
                <td role="cell" data-label={t("gate.visitor")}>
                  <strong>{row.visitor_name ?? t("gate.noName")}</strong>
                  <span className="sub">
                    {[
                      t(`kind.${row.kind}`),
                      row.company,
                      row.party_size > 1 ? t("gate.people", { count: row.party_size }) : null,
                    ]
                      .filter(Boolean)
                      .join(", ")}
                  </span>
                </td>
                <td role="cell" data-label={t("gate.vehicle")} className="nowrap">
                  {row.vehicle_number ?? "–"}
                </td>
                <td role="cell" data-label={t("common.flat")}>
                  {row.flats.map((flat) => (
                    <span key={flat.flat_id} className="sub-line">
                      {flat.label}: {t(`decision.${flat.decision}`)}
                    </span>
                  ))}
                </td>
                <td role="cell" data-label={t("common.status")}>{t(`visitStatus.${row.status}`)}</td>
                <td role="cell" data-label={t("gate.left")}>{row.left_at ? formatTime(row.left_at) : ""}</td>
                <td role="cell" data-label={t("gate.guard")}>
                  {row.guard_name && <PersonLink id={row.guard_user_id} name={row.guard_name} />}
                </td>
              </tr>
              {row.flags.length > 0 && (
                <tr role="row" className="margin-note">
                  <td role="cell" colSpan={7}>
                    <Flags flags={row.flags} explain />
                  </td>
                </tr>
              )}
            </Fragment>
          ))}
        </tbody>
      ))}
    </Table>
  );
}

function Gaps({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  const gaps = useQuery({
    queryKey: [societyId, "gaps"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/register/gaps", {
          params: { path: { society_id: societyId }, query: { since: startOfDay(localDate(7)) } },
        }),
      ),
  });
  return (
    <section className="panel">
      <h2>{t("gate.gaps")}</h2>
      <p className="hint">{t("gate.gapsHint")}</p>
      <Loaded query={gaps}>
        {(list) =>
          list.length === 0 ? (
            <p>{t("gate.noGaps")}</p>
          ) : (
            <ul>
              {list.map((gap) => (
                <li key={`${gap.device_id}-${gap.first_missing}`}>
                  {t("gate.gapItem", {
                    device: gap.device_label,
                    first: gap.first_missing,
                    last: gap.last_missing,
                    until: formatDateTime(gap.until),
                  })}
                </li>
              ))}
            </ul>
          )
        }
      </Loaded>
    </section>
  );
}

const rangeSchema = z
  .object({ start: z.string().min(1, "errors.badDate"), end: z.string().min(1, "errors.badDate") })
  .refine(
    ({ start, end }) => {
      const days = (Date.parse(end) - Date.parse(start)) / 86_400_000;
      return days >= 0 && days <= 91;
    },
    { path: ["end"], message: "gate.badRange" },
  );

function Export({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(rangeSchema),
    defaultValues: { start: localDate(30), end: localDate() },
  });
  const download = useAction(async (range: z.infer<typeof rangeSchema>) => {
    const blob = await call(
      api.GET("/api/societies/{society_id}/register/export", {
        params: { path: { society_id: societyId }, query: range },
        parseAs: "blob",
      }),
    );
    saveBlob(blob as Blob, `gate-register-${range.start}-to-${range.end}.csv`);
  });
  return (
    <section className="panel">
      <h2>{t("gate.exportTitle")}</h2>
      <p className="hint">{t("gate.exportHint")}</p>
      <form className="filters" onSubmit={form.handleSubmit((v) => download.mutate(v))} noValidate>
        <Field label={t("common.from")} error={form.formState.errors.start?.message}>
          <input type="date" {...form.register("start")} />
        </Field>
        <Field label={t("common.to")} error={form.formState.errors.end?.message}>
          <input type="date" {...form.register("end")} />
        </Field>
        <SubmitButton busy={download.isPending} busyText={t("common.loading")}>
          {t("gate.export")}
        </SubmitButton>
      </form>
      <FormError message={download.error ? errorText(t, download.error) : null} />
    </section>
  );
}
