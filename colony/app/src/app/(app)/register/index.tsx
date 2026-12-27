import { router, useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import type { RegisterRow } from "../../../api/types";
import { usePages } from "../../../features/api";
import { formatTime } from "../../../features/format";
import { Header } from "../../../features/TopBar";
import { Body, Button, Card, Chip, Choices, Loadable, Muted, Row, Screen, Strong } from "../../../ui";

export default function Register() {
  const { t } = useTranslation();
  const { societyId } = useLocalSearchParams<{ societyId: string }>();
  const [flagged, setFlagged] = useState<"all" | "flagged">("all");
  const list = usePages<RegisterRow>(`/api/societies/${societyId}/register`, {
    flagged: flagged === "flagged",
  });
  return (
    <Screen onRefresh={() => void list.refetch()}>
      <Header title={t("home.register")} />
      <Choices
        options={[
          { value: "all", label: t("home.register") },
          { value: "flagged", label: t("register.flaggedOnly") },
        ]}
        value={flagged}
        onChange={setFlagged}
      />
      <Loadable query={list} empty={!list.items.length}>
        {list.items.map((row) => (
          <Card key={row.id} onPress={() => router.push({ pathname: "/register/[id]", params: { id: row.id, societyId } })}>
            <Strong>
              {row.flats.map((f) => f.label).join(", ")} · {row.visitor_name ?? row.company ?? t(`kind.${row.kind}`)}
            </Strong>
            <Row>
              <Chip label={t(`kind.${row.kind}`)} />
              <Chip tone="soft" label={t(`visitStatus.${row.status}`)} />
              {row.flags.map((flag) => (
                <Chip key={flag} tone="warn" label={t(`register.flags.${flag}`)} />
              ))}
            </Row>
            {row.vehicle_number ? <Body>{row.vehicle_number}</Body> : null}
            <Muted>{formatTime(row.arrived_at)}</Muted>
          </Card>
        ))}
        {list.hasNextPage ? (
          <Button kind="secondary" label={t("common.more")} onPress={() => list.fetchNextPage()} />
        ) : null}
      </Loadable>
    </Screen>
  );
}
