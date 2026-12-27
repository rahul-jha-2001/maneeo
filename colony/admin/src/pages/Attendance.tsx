import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useMe } from "../shell/me";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Confirm, Dialog, Empty, Loaded, PageHead } from "../ui/components";
import { errorText } from "../ui/errors";
import { formatDate, formatDateTime, formatTime, localDate, localDateTime, withOffset } from "../ui/format";
import { Field, FormError } from "../ui/form";
import { useAction } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";

type Row = Schemas["AttendanceRow"];
type Body = Schemas["AttendanceIn"];
const VIEWS = ["day", "month"] as const;

export function Attendance() {
  const { t } = useTranslation();
  const [view, setView] = useState<(typeof VIEWS)[number]>("day");
  return (
    <>
      <PageHead title={t("nav.attendance")}>
        {VIEWS.map((name) => (
          <button
            key={name}
            type="button"
            className="toggle"
            aria-pressed={view === name}
            onClick={() => setView(name)}
          >
            {t(`attendance.${name}`)}
          </button>
        ))}
      </PageHead>
      {view === "day" ? <Day /> : <Month />}
    </>
  );
}

/** A save replaces the whole row, so what stays is sent again. */
function useSave(day: string, done?: () => void) {
  const { society } = useSociety();
  return useAction(
    ({ roleId, body }: { roleId: string; body: Body }) =>
      call(
        api.PUT("/api/societies/{society_id}/attendance/{role_id}/{day}", {
          params: { path: { society_id: society.id, role_id: roleId, day } },
          body,
        }),
      ),
    done,
  );
}

const kept = (row: Row): Body => ({ came_at: row.came_at, left_at: row.left_at, note: row.note });

function Day() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const me = useMe();
  const today = localDate();
  const [day, setDay] = useState(today);
  const [open, setOpen] = useState<{ kind: "edit" | "remove"; row: Row } | null>(null);
  const close = () => setOpen(null);
  const rows = useQuery({
    queryKey: [society.id, "attendance", day],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/attendance", {
          params: { path: { society_id: society.id }, query: { day } },
        }),
      ),
  });
  const save = useSave(day);
  const mark = (row: Row, field: "came_at" | "left_at") =>
    save.mutate({
      roleId: row.role_id,
      body: { ...kept(row), [field]: new Date().toISOString() },
    });
  // Leaving after midnight shows its date too.
  const leftAt = (value: string) =>
    localDateTime(value).startsWith(day) ? formatTime(value) : formatDateTime(value);

  return (
    <>
      <div className="filters">
        <Field label={t("attendance.date")}>
          <input
            type="date"
            max={today}
            value={day}
            onChange={(e) => {
              save.reset();
              setDay(e.target.value && e.target.value < today ? e.target.value : today);
            }}
          />
        </Field>
      </div>
      <FormError message={save.error ? errorText(t, save.error) : null} />
      <Loaded query={rows}>
        {(list) =>
          list.length === 0 ? (
            <Empty>{t("attendance.empty")}</Empty>
          ) : (
            <table>
              <thead>
                <tr>
                  <th>{t("common.name")}</th>
                  <th>{t("staff.role")}</th>
                  <th>{t("attendance.cameAt")}</th>
                  <th>{t("attendance.leftAt")}</th>
                  <th>{t("common.note")}</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {list.map((row) => (
                  <tr key={row.role_id}>
                    <td data-label={t("common.name")}>
                      <PersonLink id={row.user_id} name={row.name} />
                    </td>
                    <td data-label={t("staff.role")}>{t(`role.${row.role}`)}</td>
                    <td data-label={t("attendance.cameAt")}>
                      {row.came_at && formatTime(row.came_at)}
                    </td>
                    <td data-label={t("attendance.leftAt")}>{row.left_at && leftAt(row.left_at)}</td>
                    <td data-label={t("common.note")}>{row.note}</td>
                    <td className="actions">
                      {(row.user_id !== me.user.id || access.can("admins")) && (
                        <>
                          {day === today && !row.came_at && (
                            <button
                              type="button"
                              className="primary"
                              disabled={save.isPending}
                              onClick={() => mark(row, "came_at")}
                            >
                              {t("attendance.came")}
                            </button>
                          )}
                          {day === today && row.came_at && !row.left_at && (
                            <button
                              type="button"
                              className="primary"
                              disabled={save.isPending}
                              onClick={() => mark(row, "left_at")}
                            >
                              {t("attendance.left")}
                            </button>
                          )}
                          <button type="button" onClick={() => setOpen({ kind: "edit", row })}>
                            {t("common.edit")}
                          </button>
                          {(row.came_at || row.note) && (
                            <button type="button" onClick={() => setOpen({ kind: "remove", row })}>
                              {t("common.remove")}
                            </button>
                          )}
                        </>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )
        }
      </Loaded>
      {open?.kind === "edit" && (
        <Dialog title={open.row.name} onClose={close}>
          <EditDay day={day} row={open.row} done={close} />
        </Dialog>
      )}
      {open?.kind === "remove" && <Remove day={day} row={open.row} onClose={close} />}
    </>
  );
}

function EditDay({ day, row, done }: { day: string; row: Row; done: () => void }) {
  const { t } = useTranslation();
  const start = {
    came: row.came_at ? localDateTime(row.came_at).slice(11) : "",
    left: row.left_at ? localDateTime(row.left_at) : "",
    note: row.note ?? "",
  };
  const form = useForm({ defaultValues: start });
  const save = useSave(day, done);
  return (
    <ActionForm
      onSubmit={form.handleSubmit((v) =>
        save.mutate({
          roleId: row.role_id,
          body: {
            // A time left alone is sent as it was, seconds and all.
            came_at:
              v.came === start.came ? row.came_at : v.came ? withOffset(`${day}T${v.came}`) : null,
            left_at: v.left === start.left ? row.left_at : v.left ? withOffset(v.left) : null,
            note: v.note.trim() || null,
          },
        }),
      )}
      action={save}
      submit={t("common.save")}
    >
      <p className="hint">{formatDate(day)}</p>
      <Field label={t("attendance.cameAt")}>
        <input type="time" {...form.register("came")} />
      </Field>
      <Field label={t("attendance.leftAt")}>
        <input type="datetime-local" {...form.register("left")} />
      </Field>
      <Field label={t("common.note")} hint={t("common.optional")}>
        <input maxLength={500} {...form.register("note")} />
      </Field>
    </ActionForm>
  );
}

function Remove({ day, row, onClose }: { day: string; row: Row; onClose: () => void }) {
  const { t } = useTranslation();
  const remove = useSave(day, onClose);
  return (
    <Confirm
      title={t("attendance.removeTitle")}
      body={t("attendance.removeBody", { name: row.name, on: formatDate(day) })}
      action={t("common.remove")}
      busy={remove.isPending}
      error={remove.error}
      onConfirm={() => remove.mutate({ roleId: row.role_id, body: {} })}
      onClose={onClose}
    />
  );
}

function Month() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const current = localDate().slice(0, 7);
  const [month, setMonth] = useState(current);
  const rows = useQuery({
    queryKey: [society.id, "attendance-month", month],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/attendance/month", {
          params: { path: { society_id: society.id }, query: { month } },
        }),
      ),
  });
  return (
    <>
      <div className="filters">
        <Field label={t("attendance.month")}>
          <input
            type="month"
            max={current}
            value={month}
            onChange={(e) => setMonth(e.target.value || current)}
          />
        </Field>
      </div>
      <Loaded query={rows}>
        {(list) =>
          list.length === 0 ? (
            <Empty>{t("attendance.empty")}</Empty>
          ) : (
            <table>
              <thead>
                <tr>
                  <th>{t("common.name")}</th>
                  <th>{t("staff.role")}</th>
                  <th>{t("attendance.days")}</th>
                  <th>{t("attendance.hours")}</th>
                </tr>
              </thead>
              <tbody>
                {list.map((row) => (
                  <tr key={row.role_id}>
                    <td data-label={t("common.name")}>
                      <PersonLink id={row.user_id} name={row.name} />
                    </td>
                    <td data-label={t("staff.role")}>{t(`role.${row.role}`)}</td>
                    <td data-label={t("attendance.days")}>{row.days_came}</td>
                    <td data-label={t("attendance.hours")}>
                      {t("attendance.duration", {
                        h: Math.floor(row.minutes / 60),
                        m: row.minutes % 60,
                      })}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )
        }
      </Loaded>
    </>
  );
}
