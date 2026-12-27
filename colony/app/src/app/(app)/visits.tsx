import { useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";

import type { VisitOut } from "../../api/types";
import { usePages } from "../../features/api";
import { Header, ResidentBar } from "../../features/TopBar";
import { VisitCard } from "../../features/VisitCard";
import { useProfiles } from "../../session";
import { Button, Loadable, Screen } from "../../ui";

export default function Visits() {
  const { t } = useTranslation();
  const { societyId } = useLocalSearchParams<{ societyId: string }>();
  const { me } = useProfiles();
  const flats = me?.societies.find((s) => s.id === societyId)?.flats ?? [];
  const list = usePages<VisitOut>(`/api/societies/${societyId}/visits`);
  return (
    <Screen onRefresh={() => void list.refetch()} bottom={<ResidentBar societyId={societyId} />}>
      <Header title={t("home.visitors")} />
      <Loadable query={list} empty={!list.items.length}>
        {list.items.map((visit) => (
          <VisitCard
            key={visit.id}
            societyId={societyId}
            visit={visit}
            flat={flats.find((f) => visit.flats.some((v) => v.flat_id === f.id)) ?? null}
            link
          />
        ))}
        {list.hasNextPage ? (
          <Button kind="secondary" label={t("common.more")} onPress={() => list.fetchNextPage()} />
        ) : null}
      </Loadable>
    </Screen>
  );
}
