import { router } from "expo-router";
import { useTranslation } from "react-i18next";

import { useSession } from "../session";
import { useGate } from "../gate/context";
import { Button, Card, Chip, Row, Strong } from "../ui";

/** Always in sight: connection, what is not sent yet, and what the server refused. */
export function GateBanner() {
  const { t } = useTranslation();
  const { state } = useGate();
  return (
    <>
      <Row>
        <Chip
          label={state.online ? t("gate.online") : t("gate.offline")}
          tone={state.online ? "soft" : "warn"}
        />
        {state.unsent ? <Chip label={t("gate.unsent", { count: state.unsent })} tone="warn" /> : null}
      </Row>
      {state.rejected.length ? (
        <Button
          kind="danger"
          label={t("gate.rejected", { count: state.rejected.length })}
          onPress={() => router.push("/gate/rejected")}
        />
      ) : null}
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
