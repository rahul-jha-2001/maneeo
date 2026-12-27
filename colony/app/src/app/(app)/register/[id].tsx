import { useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";

import type { RegisterDetail } from "../../../api/types";
import { useGet } from "../../../features/api";
import { formatTime } from "../../../features/format";
import { PersonName } from "../../../features/PersonName";
import { Header } from "../../../features/TopBar";
import { VisitCard } from "../../../features/VisitCard";
import { Body, Card, Chip, Loadable, Muted, Row, Screen, Strong, Title } from "../../../ui";

export default function RegisterEntry() {
  const { t } = useTranslation();
  const { id, societyId } = useLocalSearchParams<{ id: string; societyId: string }>();
  const entry = useGet<RegisterDetail>(`/api/societies/${societyId}/register/${id}`);
  const data = entry.data;
  return (
    <Screen>
      <Header title={t("home.register")} />
      <Loadable query={entry}>
        {data ? (
          <>
            <VisitCard societyId={societyId} visit={data} flat={null} />
            {data.visitor_phone ? <Body>{data.visitor_phone}</Body> : null}
            {data.guard_name ? (
              <Body>
                <PersonName societyId={societyId} id={data.guard_user_id}>
                  {t("register.guard", { name: data.guard_name })}
                </PersonName>
              </Body>
            ) : null}
            {data.details_removed ? <Muted>{t("register.removed")}</Muted> : null}
            <Row>
              {data.flags.map((flag) => (
                <Chip key={flag} tone="warn" label={t(`register.flags.${flag}`)} />
              ))}
            </Row>
            {data.corrections.length ? <Title>{t("register.corrections")}</Title> : null}
            {data.corrections.map((c) => (
              <Card key={`${c.field}${c.created_at}`}>
                <Strong>
                  {c.field}: {c.new_value ?? "–"}
                </Strong>
                <Body>{c.reason}</Body>
                <Muted>
                  <PersonName societyId={societyId} id={c.by_user_id}>
                    {c.by}
                  </PersonName>
                  {" · "}
                  {formatTime(c.created_at)}
                </Muted>
              </Card>
            ))}
            <Title>{t("register.events")}</Title>
            {data.events.map((event, index) => (
              <Card key={index}>
                <Strong>
                  {t(`register.event.${event.kind}`)}
                  {event.flat_label ? ` · ${event.flat_label}` : ""}
                </Strong>
                <Muted>
                  <PersonName societyId={societyId} id={event.by_user_id}>
                    {event.by}
                  </PersonName>
                  {" · "}
                  {formatTime(event.occurred_at)}
                </Muted>
              </Card>
            ))}
          </>
        ) : null}
      </Loadable>
    </Screen>
  );
}
