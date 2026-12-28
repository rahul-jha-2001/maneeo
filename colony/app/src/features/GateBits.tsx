import { router } from "expo-router";
import { useTranslation } from "react-i18next";

import { useSession } from "../session";
import { useGate } from "../gate/context";
import { Body, Button, Card, Chip, Row, Strong, Title } from "../ui";

/** Always in sight. Without internet nothing can be saved, so that has to be hard to miss. */
export function GateBanner() {
  const { t } = useTranslation();
  const { state } = useGate();
  return (
    <>
      {state.online ? (
        <Row>
          <Chip label={t("gate.online")} tone="soft" />
        </Row>
      ) : (
        <Card tone="danger">
          <Title accessibilityLiveRegion="assertive">{t("gate.offline")}</Title>
          <Body>{t("gate.offlineHint")}</Body>
        </Card>
      )}
      {state.revoked ? (
        <Card tone="danger">
          <Strong>{t("gate.revoked")}</Strong>
          <Button label={t("gate.scanNew")} onPress={() => router.push("/gate-setup")} />
        </Card>
      ) : null}
    </>
  );
}

export function useGateName() {
  return useSession().gatePhone?.gate_name ?? "";
}
