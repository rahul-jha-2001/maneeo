import { useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";

import type { VisitOut } from "../../../api/types";
import { useGet } from "../../../features/api";
import { Header } from "../../../features/TopBar";
import { VisitCard } from "../../../features/VisitCard";
import { useProfiles } from "../../../session";
import { Loadable, Screen } from "../../../ui";

export default function VisitAlert() {
  const { t } = useTranslation();
  const { id, societyId } = useLocalSearchParams<{ id: string; societyId: string }>();
  const { me } = useProfiles();
  const visit = useGet<VisitOut>(
    `/api/societies/${societyId}/visits/${id}`,
    undefined,
    (q) => (q.state.data?.status === "waiting" ? 4000 : 5000),
  );
  const flats = me?.societies.find((s) => s.id === societyId)?.flats ?? [];
  const mine = flats.filter((f) => visit.data?.flats.some((v) => v.flat_id === f.id));
  return (
    <Screen>
      <Header title={t("home.gate")} />
      <Loadable query={visit}>
        {visit.data
          ? (mine.length ? mine : [null]).map((flat) => (
              <VisitCard key={flat?.id ?? "none"} societyId={societyId} visit={visit.data} flat={flat} full />
            ))
          : null}
      </Loadable>
    </Screen>
  );
}
