import { useQuery } from "@tanstack/react-query";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { Empty, Loaded, PageHead } from "../ui/components";
import { errorText } from "../ui/errors";
import { formatDateTime } from "../ui/format";
import { FormError } from "../ui/form";
import { useAction } from "../ui/hooks";

export function ChatReports() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const query = useQuery({
    queryKey: [society.id, "chat-reports"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/chat/reports", {
          params: { path: { society_id: society.id } },
        }),
      ),
  });
  return (
    <>
      <PageHead title={t("nav.chat-reports")} />
      <p className="hint">{t("chatReports.intro")}</p>
      <Loaded query={query}>
        {(reports) =>
          reports.length === 0 ? (
            <Empty>{t("chatReports.empty")}</Empty>
          ) : (
            <ul>
              {reports.map((report) => (
                <Report key={report.message_id} report={report} societyId={society.id} />
              ))}
            </ul>
          )
        }
      </Loaded>
    </>
  );
}

function Report({ report, societyId }: { report: Schemas["ReportOut"]; societyId: string }) {
  const { t } = useTranslation();
  const resolve = useAction((resolution: "removed" | "kept") =>
    call(
      api.POST("/api/societies/{society_id}/chat/reports/{message_id}/resolve", {
        params: { path: { society_id: societyId, message_id: report.message_id } },
        body: { resolution },
      }),
    ),
  );
  return (
    <li className="ticket">
      <span className="chips">
        <span className="chip">
          {report.kind === "block"
            ? t("chatReports.block", { name: report.block ?? "" })
            : t(`chatReports.${report.kind}`)}
        </span>
      </span>
      {report.body && <p className="description">{report.body}</p>}
      {report.photo && (
        <div className="photos">
          <a href={report.photo.url} target="_blank" rel="noreferrer">
            <img src={report.photo.url} alt={t("common.photo")} />
          </a>
        </div>
      )}
      <span className="hint">
        {t("chatReports.by", { who: report.sender, at: formatDateTime(report.sent_at) })}
      </span>
      <span>{t("chatReports.reasons", { reasons: [...new Set(report.reasons)].join(", ") })}</span>
      <FormError message={resolve.error ? errorText(t, resolve.error) : null} />
      <div className="actions">
        <button
          type="button"
          className="danger"
          disabled={resolve.isPending}
          onClick={() => resolve.mutate("removed")}
        >
          {t("chatReports.remove")}
        </button>
        <button type="button" disabled={resolve.isPending} onClick={() => resolve.mutate("kept")}>
          {t("chatReports.keep")}
        </button>
      </div>
    </li>
  );
}
