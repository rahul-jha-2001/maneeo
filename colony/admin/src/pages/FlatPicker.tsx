import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { Loaded } from "../ui/components";
import { Check, Field } from "../ui/form";

export type Audience = Schemas["Audience"];
type Flat = Schemas["BillableFlat"];
const SCOPES = ["all", "blocks", "flats"] as const;

export const EVERYONE: Audience = {
  scope: "all",
  block_ids: [],
  flat_ids: [],
  excluded_flat_ids: [],
};

export function useBillableFlats() {
  const { society } = useSociety();
  return useQuery({
    queryKey: [society.id, "billable-flats"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/billing/flats", {
          params: { path: { society_id: society.id } },
        }),
      ),
  });
}

const swap = (list: string[], id: string) =>
  list.includes(id) ? list.filter((i) => i !== id) : [...list, id];

/** Included by the choice of everyone or a block, before single flats are ticked or unticked. */
const byScope = (who: Audience, flat: Flat) =>
  who.scope === "all" || (flat.block_id !== null && who.block_ids.includes(flat.block_id));

const isIncluded = (who: Audience, flat: Flat) =>
  !who.excluded_flat_ids.includes(flat.flat_id) &&
  (byScope(who, flat) || who.flat_ids.includes(flat.flat_id));

function toggle(who: Audience, flat: Flat): Audience {
  return byScope(who, flat)
    ? { ...who, excluded_flat_ids: swap(who.excluded_flat_ids, flat.flat_id) }
    : { ...who, flat_ids: swap(who.flat_ids, flat.flat_id) };
}

function toggleBlock(who: Audience, blockId: string, flats: Flat[]): Audience {
  // Choosing a block again starts from the whole block.
  const inBlock = new Set(flats.filter((f) => f.block_id === blockId).map((f) => f.flat_id));
  const others = (id: string) => !inBlock.has(id);
  return {
    ...who,
    block_ids: swap(who.block_ids, blockId),
    flat_ids: who.flat_ids.filter(others),
    excluded_flat_ids: who.excluded_flat_ids.filter(others),
  };
}

export const hasChoice = (who: Audience) =>
  who.scope === "all" || (who.scope === "blocks" ? who.block_ids : who.flat_ids).length > 0;

/** Everyone, some blocks or some flats, and then single flats ticked or unticked. */
export function FlatPicker({ who, onChange }: { who: Audience; onChange: (who: Audience) => void }) {
  const { t } = useTranslation();
  const query = useBillableFlats();
  const [find, setFind] = useState("");
  return (
    <Loaded query={query}>
      {(flats) => {
        const blocks = [
          ...new Map(flats.flatMap((f) => (f.block_id ? [[f.block_id, f.block] as const] : []))),
        ];
        const count = flats.filter((f) => isIncluded(who, f)).length;
        const wanted = find.trim().toLowerCase();
        const list = (
          <>
            <Field label={t("help.findFlat")}>
              <input type="search" value={find} onChange={(e) => setFind(e.target.value)} />
            </Field>
            <div className="flat-grid">
              {flats
                .filter((f) => f.flat.toLowerCase().includes(wanted))
                .map((f) => (
                  <Check
                    key={f.flat_id}
                    label={f.flat}
                    checked={isIncluded(who, f)}
                    onChange={() => onChange(toggle(who, f))}
                  />
                ))}
            </div>
          </>
        );
        return (
          <fieldset className="choices">
            <legend>{t("money.who")}</legend>
            <div className="scopes">
              {SCOPES.filter((scope) => scope !== "blocks" || blocks.length > 0).map((scope) => (
                <label key={scope} className="check">
                  <input
                    type="radio"
                    name="scope"
                    checked={who.scope === scope}
                    onChange={() => onChange({ ...EVERYONE, scope })}
                  />
                  <span>{t(`money.scope.${scope}`)}</span>
                </label>
              ))}
            </div>
            {who.scope === "blocks" && (
              <div className="flat-grid">
                {blocks.map(([id, name]) => (
                  <Check
                    key={id}
                    label={t("money.blockName", { name })}
                    checked={who.block_ids.includes(id)}
                    onChange={() => onChange(toggleBlock(who, id, flats))}
                  />
                ))}
              </div>
            )}
            {who.scope === "flats"
              ? list
              : hasChoice(who) && (
                  <details>
                    <summary>{t("money.includeExclude")}</summary>
                    {list}
                  </details>
                )}
            <p className="hint">{t("money.flatsChosen", { count, total: flats.length })}</p>
          </fieldset>
        );
      }}
    </Loaded>
  );
}
