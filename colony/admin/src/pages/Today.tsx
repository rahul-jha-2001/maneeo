import { useQuery } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import { useSociety } from "../shell/society";
import { Failed, Loaded, PageHead } from "../ui/components";
import { localDate, startOfDay } from "../ui/format";

export function Today() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const societyId = society.id;
  const path = { society_id: societyId };
  const counts = useQuery({
    queryKey: [societyId, "counts"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/requests/counts", { params: { path } })),
    refetchInterval: 30_000,
  });
  const gate = useQuery({
    queryKey: [societyId, "gate-today"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/register/today", { params: { path } })),
    refetchInterval: 30_000,
  });
  const overdue = useQuery({
    queryKey: [societyId, "overdue"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/requests", {
          params: { path, query: { view: "office", overdue: true, limit: 10 } },
        }),
      ),
  });
  const gaps = useQuery({
    queryKey: [societyId, "gaps"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/register/gaps", {
          params: { path, query: { since: startOfDay(localDate(7)) } },
        }),
      ),
  });

  const missing = new Map<string, number>();
  for (const gap of gaps.data ?? []) {
    const count = gap.last_missing - gap.first_missing + 1;
    missing.set(gap.device_label, (missing.get(gap.device_label) ?? 0) + count);
  }
  const queued = counts.data?.queued ?? 0;
  const flagged = gate.data?.flagged_today ?? 0;
  const requests = { to: "/p/$societyId/requests", params: { societyId } } as const;
  const register = { to: "/p/$societyId/gate", params: { societyId } } as const;
  const settled = [counts, gate, overdue, gaps].every((q) => q.data !== undefined);
  const nothing = settled && !queued && !flagged && !overdue.data?.items.length && !missing.size;

  return (
    <>
      <PageHead title={t("nav.today")} />
      <div className="columns">
        <section className="panel">
          <h2>{t("today.requests")}</h2>
          <Loaded query={counts}>
            {(c) => (
              <ul className="tally">
                <li>
                  <Link {...requests} search={{ view: "list", status: "queued" }}>
                    <span>{t("today.queued")}</span> <strong>{c.queued}</strong>
                  </Link>
                </li>
                <li>
                  <Link {...requests}>
                    <span>{t("today.inProgress")}</span> <strong>{c.in_progress}</strong>
                  </Link>
                </li>
                <li className={c.overdue ? "late" : undefined}>
                  <Link {...requests} search={{ view: "list", overdue: true }}>
                    <span>{t("today.overdue")}</span> <strong>{c.overdue}</strong>
                  </Link>
                </li>
                <li>
                  <Link {...requests} search={{ view: "list", status: "done" }}>
                    <span>{t("today.done")}</span> <strong>{c.done}</strong>
                  </Link>
                </li>
              </ul>
            )}
          </Loaded>
        </section>
        <section className="panel">
          <h2>{t("today.gate")}</h2>
          <Loaded query={gate}>
            {(g) => (
              <ul className="tally">
                {(
                  [
                    ["today.entries", g.entries_today, {}],
                    ["today.inside", g.inside_now, {}],
                    ["today.waiting", g.waiting_now, {}],
                    ["today.flagged", g.flagged_today, { from: localDate(), flagged: true }],
                  ] as const
                ).map(([key, value, search]) => (
                  <li key={key}>
                    <Link {...register} search={search}>
                      <span>{t(key)}</span> <strong>{value}</strong>
                    </Link>
                  </li>
                ))}
              </ul>
            )}
          </Loaded>
        </section>
      </div>
      <section className="panel">
        <h2>{t("today.attention")}</h2>
        {overdue.error && <Failed error={overdue.error} retry={() => void overdue.refetch()} />}
        {gaps.error && <Failed error={gaps.error} retry={() => void gaps.refetch()} />}
        {nothing && <p className="state">{t("today.nothing")}</p>}
        <ul className="attention">
          {overdue.data?.items.map((request) => (
            <li key={request.id}>
              <Link
                to="/p/$societyId/requests/$requestId"
                params={{ societyId, requestId: request.id }}
              >
                {t("today.overdueItem", { number: request.number, title: request.title })}
              </Link>
            </li>
          ))}
          {queued > 0 && (
            <li>
              <Link {...requests} search={{ view: "list", status: "queued" }}>
                {t("today.queuedItem", { count: queued })}
              </Link>
            </li>
          )}
          {flagged > 0 && (
            <li>
              <Link {...register} search={{ from: localDate(), flagged: true }}>
                {t("today.flaggedItem", { count: flagged })}
              </Link>
            </li>
          )}
          {[...missing].map(([device, count]) => (
            <li key={device}>
              <Link {...register}>{t("today.gapItem", { device, count })}</Link>
            </li>
          ))}
        </ul>
      </section>
    </>
  );
}
