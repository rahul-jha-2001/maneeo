import { useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";

import type { DailyHelpOut } from "../../api/types";
import { useGet } from "../../features/api";
import { formatTime } from "../../features/format";
import { PersonName } from "../../features/PersonName";
import { Header } from "../../features/TopBar";
import { Body, Card, Chip, Loadable, Muted, Screen, Strong } from "../../ui";

export default function DailyHelp() {
  const { t } = useTranslation();
  const { societyId } = useLocalSearchParams<{ societyId: string }>();
  const help = useGet<DailyHelpOut[]>(`/api/societies/${societyId}/daily-help`);
  return (
    <Screen onRefresh={() => void help.refetch()}>
      <Header title={t("home.dailyHelp")} />
      <Muted>{t("help.ask")}</Muted>
      <Loadable query={help} empty={!help.data?.length}>
        {help.data
          ?.filter((h) => h.is_active)
          .map((h) => (
            <Card key={h.id}>
              <Strong>
                <PersonName societyId={societyId} id={h.user_id}>
                  {h.name}
                </PersonName>
              </Strong>
              <Body>{h.relations.map((r) => t(`relation.${r}`)).join(", ")}</Body>
              <Muted>{t("help.works", { flats: h.flats.map((f) => f.label).join(", ") })}</Muted>
              {h.inside_since ? (
                <Chip tone="soft" label={t("help.insideSince", { time: formatTime(h.inside_since) })} />
              ) : null}
            </Card>
          ))}
      </Loadable>
    </Screen>
  );
}
