import { useTranslation } from "react-i18next";

import { useGate } from "../../gate/context";
import { formatTime } from "../../features/format";
import { Header } from "../../features/TopBar";
import { en } from "../../i18n/en";
import { Body, Card, Muted, Screen, Strong } from "../../ui";

export default function Rejected() {
  const { t } = useTranslation();
  const { state } = useGate();
  // A label is "step · flats · name".
  const describe = (label: string) => {
    const [step = "", ...rest] = label.split(" · ");
    const word =
      step in en.register.event ? t(`register.event.${step as keyof typeof en.register.event}`) : step;
    return [word, ...rest].join(" · ");
  };
  return (
    <Screen top={<Header title={t("gate.rejectedTitle")} />}>
      <Body>{t("gate.rejectedHint")}</Body>
      {state.rejected.map((item) => (
        <Card key={item.pos} tone="danger">
          <Strong>
            {t(`gate.reject.${item.code in en.gate.reject ? (item.code as keyof typeof en.gate.reject) : "other"}`)}
          </Strong>
          {item.label ? <Body>{describe(item.label)}</Body> : null}
          <Muted>
            {formatTime(item.at)} · {item.code}
          </Muted>
        </Card>
      ))}
    </Screen>
  );
}
