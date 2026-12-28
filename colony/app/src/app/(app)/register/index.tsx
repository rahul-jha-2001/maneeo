import { router, useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import type { FlatOut, RegisterRow } from "../../../api/types";
import { useGet, usePages } from "../../../features/api";
import { indiaDay } from "../../../features/attendance";
import { formatDate, formatTime } from "../../../features/format";
import { Header, NavBar } from "../../../features/TopBar";
import { Body, Button, Card, Chip, Choices, Field, Loadable, Muted, Row, Screen, Strong } from "../../../ui";
import { useNow } from "../../../ui/useNow";

const DAY = 24 * 3600_000;
const ALL = "all";

/** One whole day of the society (India), as the server wants it; the end is not included. */
function dayRange(day: string) {
  const next = indiaDay(Date.parse(`${day}T00:00:00+05:30`) + DAY);
  return { start: `${day}T00:00:00+05:30`, end: `${next}T00:00:00+05:30` };
}

export default function Register() {
  const { t } = useTranslation();
  const params = useLocalSearchParams<{ societyId: string; flagged?: string }>();
  const { societyId } = params;
  const [flagged, setFlagged] = useState<"all" | "flagged">(params.flagged ? "flagged" : "all");
  const [text, setText] = useState("");
  const [flatText, setFlatText] = useState("");
  const [flat, setFlat] = useState<FlatOut | null>(null);
  const [day, setDay] = useState(ALL);
  const [days, setDays] = useState(7);
  const now = useNow(60_000);
  const wanted = flatText.trim();
  const flats = useGet<FlatOut[]>(wanted ? `/api/societies/${societyId}/flats` : null, { q: wanted });
  const list = usePages<RegisterRow>(`/api/societies/${societyId}/register`, {
    flagged: flagged === "flagged",
    ...(text.trim() ? { q: text.trim() } : {}),
    ...(flat ? { flat_id: flat.id } : {}),
    ...(day === ALL ? {} : dayRange(day)),
  });
  const dayOptions = Array.from({ length: days }, (_, back) => {
    const value = indiaDay(now - back * DAY);
    const label =
      back === 0 ? t("request.today") : back === 1 ? t("register.yesterday") : formatDate(`${value}T12:00:00+05:30`);
    return { value, label };
  });

  return (
    <Screen
      onRefresh={() => void list.refetch()}
      top={<Header tab title={t("home.register")} />}
      bottom={<NavBar />}
    >
      <Choices
        options={[
          { value: "all", label: t("register.all") },
          { value: "flagged", label: t("register.flaggedOnly") },
        ]}
        value={flagged}
        onChange={setFlagged}
      />
      <Field label={t("register.search")} value={text} onChangeText={setText} maxLength={60} autoCorrect={false} />
      {flat ? (
        <Button kind="secondary" label={`${flat.label} ✕`} onPress={() => setFlat(null)} />
      ) : (
        <>
          <Field label={t("register.flat")} value={flatText} onChangeText={setFlatText} maxLength={60} autoCorrect={false} />
          {wanted
            ? flats.data?.slice(0, 8).map((f) => (
                <Button
                  key={f.id}
                  kind="secondary"
                  label={f.label}
                  onPress={() => {
                    setFlat(f);
                    setFlatText("");
                  }}
                />
              ))
            : null}
        </>
      )}
      <Choices options={[{ value: ALL, label: t("register.allDays") }, ...dayOptions]} value={day} onChange={setDay} />
      <Button kind="secondary" label={t("register.earlier")} onPress={() => setDays(days + 7)} />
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
