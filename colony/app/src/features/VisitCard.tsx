import { router } from "expo-router";
import { useTranslation } from "react-i18next";
import { StyleSheet, View } from "react-native";

import type { MeFlat, VisitOut } from "../api/types";
import { needsAnswer, needsCheck } from "../home/visits";
import { api } from "../session";
import { Body, Button, Card, Chip, ErrorText, Muted, Photo, Row, Strong } from "../ui";
import { useNow } from "../ui/useNow";
import { useSend } from "./api";
import { formatTime } from "./format";
import { PersonName } from "./PersonName";

type Props = {
  societyId: string;
  visit: VisitOut;
  flat: MeFlat | null;
  link?: boolean;
  /** The visit's own page: the photo takes the width of the card. */
  full?: boolean;
};

/** A visitor, with whatever this resident can still do about them. */
export function VisitCard({ societyId, visit, flat, link, full }: Props) {
  const { t } = useTranslation();
  const now = useNow(30_000);
  const base = `/api/societies/${societyId}/visits/${visit.id}`;
  const decide = useSend((decision: "approved" | "refused") =>
    api(`${base}/decision`, { method: "POST", body: { flat_id: flat!.id, decision } }),
  );
  const check = useSend((answer: "confirmed" | "disputed") =>
    api(`${base}/check`, { method: "POST", body: { flat_id: flat!.id, check: answer } }),
  );
  const asking = flat ? needsAnswer(visit, flat, now) : false;
  const checking = flat ? needsCheck(visit, flat) : false;
  const who = visit.visitor_name ?? visit.company ?? t(`kind.${visit.kind}`);
  const more = [
    visit.company === who ? null : visit.company,
    visit.vehicle_number,
    visit.party_size > 1 ? t("visit.people", { count: visit.party_size }) : null,
  ].filter(Boolean);
  const row = visit.flats.find((f) => f.flat_id === flat?.id);
  // The card itself already says this; only which flat it is still has to be named.
  const onlyWaiting = visit.flats.length === 1 && visit.flats[0]?.decision === "pending";

  return (
    <Card
      tone={asking ? "warn" : undefined}
      onPress={
        link ? () => router.push({ pathname: "/visit/[id]", params: { id: visit.id, societyId } }) : undefined
      }
    >
      {asking ? <Strong>{t("home.visitorWaiting")}</Strong> : null}
      {checking ? <Strong>{t("home.yourVisitor")}</Strong> : null}
      {visit.photo && full ? <Photo uri={visit.photo.url} label={t("photo.visitor")} size="full" /> : null}
      <Row>
        {visit.photo && !full ? <Photo uri={visit.photo.url} label={t("photo.visitor")} size={72} /> : null}
        <View style={styles.who}>
          <Strong>{who}</Strong>
          <Row>
            {who === t(`kind.${visit.kind}`) ? null : <Chip label={t(`kind.${visit.kind}`)} />}
            <Chip label={t(`visitStatus.${visit.status}`)} tone="soft" />
          </Row>
        </View>
      </Row>
      {more.length ? <Body>{more.join(" · ")}</Body> : null}
      <Muted>
        {visit.gate_name} · {t("visit.arrived", { time: formatTime(visit.arrived_at) })}
      </Muted>
      {visit.left_at ? <Muted>{t("visit.left", { time: formatTime(visit.left_at) })}</Muted> : null}
      {visit.flats.map((f) => (
        <Muted key={f.flat_id}>
          {f.label}
          {onlyWaiting ? null : ": "}
          {onlyWaiting ? null : f.decided_by ? (
            // Only the office view: no flat of one's own, and the card itself cannot be pressed.
            <PersonName societyId={societyId} id={flat || link ? null : f.decided_by_user_id}>
              {t("visit.answeredBy", { what: t(`decision.${f.decision}`), who: f.decided_by })}
            </PersonName>
          ) : (
            t(`decision.${f.decision}`)
          )}
        </Muted>
      ))}
      {asking ? (
        <Row>
          <Button big grow icon="check" label={t("visit.approve")} onPress={() => decide.mutateAsync("approved").catch(() => undefined)} />
          <Button big grow icon="close" kind="danger" label={t("visit.refuse")} onPress={() => decide.mutateAsync("refused").catch(() => undefined)} />
        </Row>
      ) : null}
      {checking && row ? (
        <>
          <Body>
            {t("home.recorded", {
              who: row.decided_by ?? row.label,
              what: t(`decision.${row.decision}`),
            })}
          </Body>
          <Row>
            <Button grow label={t("home.mine")} onPress={() => check.mutateAsync("confirmed").catch(() => undefined)} />
            <Button grow kind="destructive" label={t("home.notMine")} onPress={() => check.mutateAsync("disputed").catch(() => undefined)} />
          </Row>
        </>
      ) : null}
      <ErrorText error={decide.error ?? check.error} />
    </Card>
  );
}

const styles = StyleSheet.create({ who: { flex: 1, gap: 4 } });
