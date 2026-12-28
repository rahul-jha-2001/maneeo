import { useQuery } from "@tanstack/react-query";
import { Link, useNavigate, useSearch } from "@tanstack/react-router";
import { type ReactNode, useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { Empty, Failed, LoadedPages, PageHead, RequestStatus, Table } from "../ui/components";
import { formatDate, formatDateTime } from "../ui/format";
import { Check, Field } from "../ui/form";
import { usePaged } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";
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
              view: access.can("see_requests") ? "office" : "block",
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
        {access.can("requests") && (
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
      <LoadedPages query={query} empty={view === "list" ? t("requests.empty") : undefined}>
        {(items) =>
          view === "board" ? (
            <Board items={items} societyId={societyId}>
              <CancelledColumn
                societyId={societyId}
                view={access.can("see_requests") ? "office" : "block"}
                search={search}
              />
            </Board>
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

function Worker({ request }: { request: Schemas["RequestSummary"] }) {
  const { t } = useTranslation();
  if (!request.worker_name) return <>{t("requests.noWorker")}</>;
  return <PersonLink id={request.worker_user_id} name={request.worker_name} />;
}

function RequestLink({ request, societyId }: { request: Items["items"][number]; societyId: string }) {
  return (
    <Link to="/p/$societyId/requests/$requestId" params={{ societyId, requestId: request.id }}>
      #{request.number} {request.title}
    </Link>
  );
}

function Column({
  status,
  count,
  items,
  societyId,
  children,
}: Items & {
  status: (typeof STATUSES)[number];
  count: string | number;
  children?: ReactNode;
}) {
  const { t } = useTranslation();
  return (
    <section
      aria-label={t(`requestStatus.${status}`)}
      className={count === 0 || count === "0" ? "empty" : undefined}
    >
      <h2>
        {t(`requestStatus.${status}`)} <span className="count">{count}</span>
      </h2>
      {children}
      <ul>
        {items.map((request) => (
          <li key={request.id} className="ticket">
            <RequestLink request={request} societyId={societyId} />
            <span>
              {request.place}, {request.category}
            </span>
            <span>
              <Worker request={request} />
            </span>
            {status !== "cancelled" && (
              <span className="hint">
                {t("requests.due", { at: formatDateTime(request.due_at) })}
              </span>
            )}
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
}

/**
 * Cancelled requests only ever grow in number, so they load apart from the open ones, which
 * they would otherwise push off the board. Only the latest show; the list has the rest.
 */
function CancelledColumn({
  societyId,
  view,
  search,
}: {
  societyId: string;
  view: "office" | "block";
  search: RequestSearch;
}) {
  const { t } = useTranslation();
  const query = useQuery({
    queryKey: [societyId, "requests", "cancelled", view, search.category, search.overdue],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/requests", {
          params: {
            path: { society_id: societyId },
            query: {
              view,
              status: ["cancelled"],
              category_id: search.category,
              overdue: search.overdue,
              limit: 10,
            },
          },
        }),
      ),
  });
  const items = query.data?.items ?? [];
  const more = Boolean(query.data?.next_before);
  return (
    <Column
      status="cancelled"
      count={query.data ? `${items.length}${more ? "+" : ""}` : ""}
      items={items}
      societyId={societyId}
    >
      {query.data && items.length === 0 && <Empty>{t("requests.columnEmpty")}</Empty>}
      {!query.data && query.error && (
        <Failed error={query.error} retry={() => void query.refetch()} />
      )}
      {more && (
        <Link
          to="/p/$societyId/requests"
          params={{ societyId }}
          search={{ ...search, view: "list", status: "cancelled" }}
        >
          {t("requests.allCancelled")}
        </Link>
      )}
    </Column>
  );
}

/** What to do next first: overdue, then urgent, then the earliest due, then the oldest. */
function nextFirst(a: Schemas["RequestSummary"], b: Schemas["RequestSummary"]) {
  return (
    Number(b.is_overdue) - Number(a.is_overdue) ||
    Number(b.priority === "urgent") - Number(a.priority === "urgent") ||
    Date.parse(a.due_at) - Date.parse(b.due_at) ||
    Date.parse(a.created_at) - Date.parse(b.created_at)
  );
}

function Board({ items, societyId, children }: Items & { children: ReactNode }) {
  const { t } = useTranslation();
  return (
    <div className="board">
      {BOARD.map((status) => {
        const column = items.filter((item) => item.status === status);
        // Finished work stays newest first, as it arrives.
        if (status !== "done") column.sort(nextFirst);
        return (
          <Column
            key={status}
            status={status}
            count={column.length}
            items={column}
            societyId={societyId}
          >
            {column.length === 0 && <Empty>{t("requests.columnEmpty")}</Empty>}
          </Column>
        );
      })}
      {children}
      <p className="state board-none">{t("requests.empty")}</p>
    </div>
  );
}

function List({ items, societyId }: Items) {
  const { t } = useTranslation();
  return (
    <Table>
      <thead>
        <tr role="row">
          <th role="columnheader">{t("requests.request")}</th>
          <th role="columnheader">{t("requests.place")}</th>
          <th role="columnheader">{t("requests.category")}</th>
          <th role="columnheader">{t("requests.worker")}</th>
          <th role="columnheader">{t("common.status")}</th>
          <th role="columnheader">{t("requests.raised")}</th>
        </tr>
      </thead>
      <tbody>
        {items.map((request) => (
          <tr role="row" key={request.id}>
            <td role="cell" data-label={t("requests.request")}>
              <RequestLink request={request} societyId={societyId} />
            </td>
            <td role="cell" data-label={t("requests.place")}>{request.place}</td>
            <td role="cell" data-label={t("requests.category")}>{request.category}</td>
            <td role="cell" data-label={t("requests.worker")}>
              <Worker request={request} />
            </td>
            <td role="cell" data-label={t("common.status")}>
              <span className="chips">
                <RequestStatus request={request} />
                <Marks request={request} />
              </span>
            </td>
            <td role="cell" data-label={t("requests.raised")}>{formatDateTime(request.created_at)}</td>
          </tr>
        ))}
      </tbody>
    </Table>
  );
}
