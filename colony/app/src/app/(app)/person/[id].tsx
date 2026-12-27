import { router, useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";
import { Linking } from "react-native";

import type { PersonOut } from "../../../api/types";
import { useGet } from "../../../features/api";
import { formatDate } from "../../../features/format";
import { Header } from "../../../features/TopBar";
import { Body, Button, Card, Chip, Loadable, Muted, Row, Screen, Strong, Title } from "../../../ui";

export default function Person() {
  const { t } = useTranslation();
  const { id, societyId } = useLocalSearchParams<{ id: string; societyId: string }>();
  const query = useGet<PersonOut>(`/api/societies/${societyId}/people/${id}`);
  const person = query.data;
  const until = (day: string | null) => (day ? <Muted>{t("person.until", { on: formatDate(day) })}</Muted> : null);
  return (
    <Screen onRefresh={() => void query.refetch()}>
      <Header title={person?.name ?? ""} />
      <Loadable query={query}>
        {person ? (
          <>
            {person.has_joined ? null : <Chip tone="warn" label={t("person.notJoined")} />}
            {person.phone ? (
              <>
                <Body selectable>{person.phone}</Body>
                <Button label={t("person.call")} onPress={() => Linking.openURL(`tel:${person.phone}`)} />
              </>
            ) : null}
            {person.roles.length ? <Title>{t("person.jobs")}</Title> : null}
            {person.roles.map((r) => (
              <Card key={r.role_id}>
                <Strong>{t(`person.role.${r.role}`)}</Strong>
                {r.block ? <Body>{t("chat.block", { name: r.block })}</Body> : null}
                {until(r.ends_on)}
              </Card>
            ))}
            {person.attendance ? (
              <Body>{t("person.daysCame", { days: person.attendance.days_came })}</Body>
            ) : null}
            {person.flats.length ? <Title>{t("person.flats")}</Title> : null}
            {person.flats.map((f) => (
              <Card key={f.flat_user_id}>
                <Row>
                  <Strong>{f.label}</Strong>
                  <Chip label={t(`relation.${f.relation}`)} />
                </Row>
                {until(f.ends_on)}
              </Card>
            ))}
            {person.gate_code ? (
              <Card>
                <Strong>{t("person.gateCode", { code: person.gate_code.code })}</Strong>
                {person.gate_code.is_active ? null : <Muted>{t("person.codeOff")}</Muted>}
              </Card>
            ) : null}
            {person.requests.length ? <Title>{t("person.requests")}</Title> : null}
            {person.requests.map((r) => (
              <Card
                key={r.id}
                onPress={() => router.push({ pathname: "/requests/[id]", params: { id: r.id, societyId } })}
              >
                <Strong>
                  #{r.number} · {r.title}
                </Strong>
                <Row>
                  <Chip label={t(`request.status.${r.status}`)} tone="soft" />
                  <Muted>{t(r.part === "raised" ? "request.created" : "request.status.assigned")}</Muted>
                </Row>
              </Card>
            ))}
          </>
        ) : null}
      </Loadable>
    </Screen>
  );
}
