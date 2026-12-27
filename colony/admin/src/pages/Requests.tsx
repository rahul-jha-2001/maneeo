import { useQuery } from "@tanstack/react-query";
import { Link, useNavigate, useSearch } from "@tanstack/react-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { Empty, LoadedPages, PageHead, RequestStatus } from "../ui/components";
import { formatDate, formatDateTime } from "../ui/format";
import { Check, Field } from "../ui/form";
import { usePaged } from "../ui/hooks";
import { NewRequest } from "./NewRequest";

export const STATUSES = [
  "queued",
  "assigned",
  "visited",
  "waiting",
  "done",
  "closed",
  "cancelled",
] as const;
const BOARD = STATUSES.slice(0, 5);

export interface RequestSearch {
  view?: "board" | "list";
  status?: Schemas["RequestSummary"]["status"];
  category?: string;
  overdue?: boolean;
}

export function Requests() {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const societyId = society.id;
  const search: RequestSearch = useSearch({ strict: false });
  const navigate = useNavigate();
  const [adding, setAdding] = useState(false);
  const view = search.view ?? "board";
  const set = (next: RequestSearch) =>
    void navigate({
      to: "/p/$societyId/requests",
      params: { societyId },
      search: { ...search, ...next },
      replace: true,
    });

  const categories = useQuery({
    queryKey: [societyId, "categories"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/categories", {
          params: { path: { society_id: societyId } },
        }),
      ),
  });
  const status = view === "board" ? [...BOARD] : search.status ? [search.status] : undefined;
  const query = usePaged(
    [societyId, "requests", status, search.category, search.overdue],
    (before) =>
      call(
        api.GET("/api/societies/{society_id}/requests", {
          params: {
            path: { society_id: societyId },
            query: {
              view: access.isOffice ? "office" : "block",
              status,
              category_id: search.category,
              overdue: search.overdue,
              before,
              limit: view === "board" ? 100 : 30,
            },
          },
        }),
      ),
  );

  return (
    <>
      <PageHead title={t("nav.requests")}>
        {(["board", "list"] as const).map((name) => (
          <button
            key={name}
            type="button"
            className="toggle"
            aria-pressed={view === name}
            onClick={() => set({ view: name })}
          >
            {t(`requests.${name}`)}
          </button>
        ))}
        {access.isOffice && (
          <button type="button" className="primary" onClick={() => setAdding(true)}>
            {t("requests.new")}
          </button>
        )}
      </PageHead>
      {adding && <NewRequest societyId={societyId} onClose={() => setAdding(false)} />}
      <div className="filters">
        {view === "list" && (
          <Field label={t("common.status")}>
            <select
              value={search.status ?? ""}
              onChange={(e) =>
                set({ status: (e.target.value || undefined) as RequestSearch["status"] })
              }
            >
              <option value="">{t("common.all")}</option>
              {STATUSES.map((value) => (
                <option key={value} value={value}>
                  {t(`requestStatus.${value}`)}
                </option>
              ))}
            </select>
          </Field>
        )}
        <Field label={t("requests.category")}>
          <select
            value={search.category ?? ""}
            onChange={(e) => set({ category: e.target.value || undefined })}
          >
            <option value="">{t("common.all")}</option>
            {categories.data?.map((category) => (
              <option key={category.id} value={category.id}>
                {category.name}
              </option>
            ))}
          </select>
        </Field>
        <Check
          label={t("requests.overdueOnly")}
          checked={search.overdue ?? false}
          onChange={(e) => set({ overdue: e.target.checked || undefined })}
        />
      </div>
      <LoadedPages query={query} empty={t("requests.empty")}>
        {(items) =>
          view === "board" ? (
            <Board items={items} societyId={societyId} />
          ) : (
            <List items={items} societyId={societyId} />
          )
        }
      </LoadedPages>
    </>
  );
}

type Items = { items: Schemas["RequestSummary"][]; societyId: string };

function Marks({ request }: { request: Schemas["RequestSummary"] }) {
  const { t } = useTranslation();
  return (
    <>
      {request.priority === "urgent" && <span className="chip urgent">{t("requests.urgent")}</span>}
      {request.is_overdue && <span className="chip late">{t("requests.overdue")}</span>}
    </>
  );
}

function RequestLink({ request, societyId }: { request: Items["items"][number]; societyId: string }) {
  return (
    <Link to="/p/$societyId/requests/$requestId" params={{ societyId, requestId: request.id }}>
      #{request.number} {request.title}
    </Link>
  );
}

function Board({ items, societyId }: Items) {
  const { t } = useTranslation();
  return (
    <div className="board">
      {BOARD.map((status) => {
        const column = items.filter((item) => item.status === status);
        return (
          <section key={status} aria-label={t(`requestStatus.${status}`)}>
            <h2>
              {t(`requestStatus.${status}`)} <span className="count">{column.length}</span>
            </h2>
            {column.length === 0 && <Empty>{t("requests.columnEmpty")}</Empty>}
            <ul>
              {column.map((request) => (
                <li key={request.id} className="ticket">
                  <RequestLink request={request} societyId={societyId} />
                  <span>
                    {request.place}, {request.category}
                  </span>
                  <span>{request.worker_name ?? t("requests.noWorker")}</span>
                  <span className="hint">
                    {t("requests.due", { at: formatDateTime(request.due_at) })}
                  </span>
                  <span className="chips">
                    {status === "waiting" && <RequestStatus request={request} />}
                    <Marks request={request} />
                  </span>
                  {request.expected_on && status === "waiting" && (
                    <span className="hint">
                      {t("requests.expected", { on: formatDate(request.expected_on) })}
                    </span>
                  )}
                </li>
              ))}
            </ul>
          </section>
        );
      })}
    </div>
  );
}

function List({ items, societyId }: Items) {
  const { t } = useTranslation();
  return (
    <table>
      <thead>
        <tr>
          <th>{t("requests.request")}</th>
          <th>{t("requests.place")}</th>
          <th>{t("requests.category")}</th>
          <th>{t("requests.worker")}</th>
          <th>{t("common.status")}</th>
          <th>{t("requests.raised")}</th>
        </tr>
      </thead>
      <tbody>
        {items.map((request) => (
          <tr key={request.id}>
            <td data-label={t("requests.request")}>
              <RequestLink request={request} societyId={societyId} />
            </td>
            <td data-label={t("requests.place")}>{request.place}</td>
            <td data-label={t("requests.category")}>{request.category}</td>
            <td data-label={t("requests.worker")}>
              {request.worker_name ?? t("requests.noWorker")}
            </td>
            <td data-label={t("common.status")}>
              <span className="chips">
                <RequestStatus request={request} />
                <Marks request={request} />
              </span>
            </td>
            <td data-label={t("requests.raised")}>{formatDateTime(request.created_at)}</td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}
