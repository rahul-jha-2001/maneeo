import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { Dialog, Empty, Loaded } from "../ui/components";
import { errorText } from "../ui/errors";
import { formatMonth } from "../ui/format";
import { Field, FormError } from "../ui/form";
import { useAction } from "../ui/hooks";
import { rupees } from "../ui/money";
import { ReasonDialog } from "../ui/ReasonDialog";
import { FlatPicker, hasChoice, useBillableFlats } from "./FlatPicker";

/** Who gets the next monthly bills. */
export function ScheduleFlats({
  schedule,
  onClose,
}: {
  schedule: Schemas["ScheduleOut"];
  onClose: () => void;
}) {
  const { t } = useTranslation();
  const { society } = useSociety();
  const [who, setWho] = useState(schedule.who);
  const save = useAction(
    () =>
      call(
        api.PATCH("/api/societies/{society_id}/billing/schedules/{schedule_id}", {
          params: { path: { society_id: society.id, schedule_id: schedule.id } },
          body: { who },
        }),
      ),
    onClose,
    t("done.flatsChanged"),
  );
  return (
    <Dialog title={schedule.charges.join(", ")} onClose={onClose}>
      <p>{t("money.scheduleFlatsBody")}</p>
      <FlatPicker who={who} onChange={setWho} />
      <FormError message={save.error ? errorText(t, save.error) : null} />
      <button
        type="button"
        className="primary"
        disabled={save.isPending || !hasChoice(who)}
        onClick={() => save.mutate(undefined)}
      >
        {t("common.save")}
      </button>
    </Dialog>
  );
}

/** Bills already sent: one more flat gets the bill, or a flat's bill is cancelled. */
export function RunFlats({ run, onClose }: { run: Schemas["RunOut"]; onClose: () => void }) {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  const path = { society_id: society.id, run_id: run.id };
  const [adding, setAdding] = useState("");
  const [leaving, setLeaving] = useState<Schemas["RunBill"] | null>(null);
  const flats = useBillableFlats();
  const bills = useQuery({
    queryKey: [society.id, "run-bills", run.id],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/billing/months/{run_id}/bills", { params: { path } }),
      ),
  });
  const include = useAction(
    (flatId: string) =>
      call(
        api.POST("/api/societies/{society_id}/billing/months/{run_id}/bills", {
          params: { path },
          body: { flat_id: flatId },
        }),
      ),
    () => setAdding(""),
    t("done.billIncluded"),
  );
  if (leaving) {
    return (
      <ReasonDialog
        title={t("money.excludeTitle", { flat: leaving.flat })}
        body={t(leaving.paid_paise > 0 ? "money.excludePaidBody" : "money.excludeBody", {
          number: leaving.number,
          amount: rupees(leaving.paid_paise),
        })}
        submit={t("money.exclude")}
        said={t("done.billExcluded")}
        onSubmit={(reason) =>
          call(
            api.POST("/api/societies/{society_id}/billing/bills/{bill_id}/cancel", {
              params: { path: { society_id: society.id, bill_id: leaving.id } },
              body: { reason },
            }),
          )
        }
        onClose={() => setLeaving(null)}
      />
    );
  }
  return (
    <Dialog title={`${formatMonth(run.month)}: ${run.charges.join(", ")}`} onClose={onClose}>
      <Loaded query={bills}>
        {(list) => {
          const billed = new Set(list.map((b) => b.flat_id));
          const free = flats.data?.filter((f) => !billed.has(f.flat_id)) ?? [];
          return (
            <>
              {access.can("money") && free.length > 0 && (
                <>
                  <Field label={t("money.includeFlat")} hint={t("money.includeHint")}>
                    <select
                      value={adding}
                      onChange={(e) => {
                        include.reset();
                        setAdding(e.target.value);
                      }}
                    >
                      <option value="">{t("common.choose")}</option>
                      {free.map((f) => (
                        <option key={f.flat_id} value={f.flat_id}>
                          {f.flat}
                        </option>
                      ))}
                    </select>
                  </Field>
                  <FormError message={include.error ? errorText(t, include.error) : null} />
                  <button
                    type="button"
                    className="primary"
                    disabled={!adding || include.isPending}
                    onClick={() => include.mutate(adding)}
                  >
                    {t("money.include")}
                  </button>
                </>
              )}
              {list.length === 0 && <Empty>{t("money.noBills")}</Empty>}
              <ul className="rows">
                {list.map((b) => (
                  <li key={b.id}>
                    <span>
                      <strong>{b.flat}</strong>
                      {b.paid_paise > 0 && (
                        <span className="sub">
                          {t("money.partPaid", { amount: rupees(b.paid_paise) })}
                        </span>
                      )}
                    </span>
                    <span className="actions">
                      <span className="amount">{rupees(b.total_paise)}</span>
                      {access.can("money") && (
                        <button
                          type="button"
                          aria-label={`${t("money.exclude")} ${b.flat}`}
                          onClick={() => setLeaving(b)}
                        >
                          {t("money.exclude")}
                        </button>
                      )}
                    </span>
                  </li>
                ))}
              </ul>
            </>
          );
        }}
      </Loaded>
    </Dialog>
  );
}
