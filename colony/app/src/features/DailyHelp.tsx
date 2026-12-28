import { useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";

import type { DailyHelpOut } from "../api/types";
import { useGet } from "./api";
import { formatTime } from "./format";
import { openPerson } from "./PersonName";
import { Header } from "./TopBar";
import { Body, Card, Chip, Loadable, Muted, Screen, Strong } from "../ui";

/** Left out of the app for now: put it back under src/app to open it again. */
export function DailyHelp() {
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
            <Card key={h.id} onPress={() => openPerson(societyId, h.user_id)}>
              <Strong>{h.name}</Strong>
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
