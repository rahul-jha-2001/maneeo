import { useKeepAwake } from "expo-keep-awake";
import { StatusBar } from "expo-status-bar";
import type { ReactNode } from "react";
import { useTranslation } from "react-i18next";

import { useGateOnline } from "../gate/queries";
import { Body, Card, Title } from "../ui";
import { light, RoomyContext, ThemeContext } from "../ui/theme";
import { useNow } from "../ui/useNow";
import { gatePalette, useGateTheme } from "./gateTheme";

/** Shown whenever internet is lost. Without internet no gate step can be saved. */
export function GateBanner({ online }: { online?: boolean }) {
  const { t } = useTranslation();
  const storeOnline = useGateOnline();
  const isOnline = online ?? storeOnline;
  if (isOnline) return null;
  return (
    <Card tone="danger">
      <Title accessibilityLiveRegion="assertive">{t("gate.offline")}</Title>
      <Body>{t("gate.offlineHint")}</Body>
    </Card>
  );
}

/** Applies day/night gate colours, roomy buttons and keep-awake around gate screens. */
export function GateSurface({ children }: { children: ReactNode }) {
  useKeepAwake();
  const { choice } = useGateTheme();
  const palette = gatePalette(choice, useNow(30_000));
  return (
    <ThemeContext.Provider value={palette}>
      <StatusBar style={palette === light ? "dark" : "light"} />
      <RoomyContext.Provider value>{children}</RoomyContext.Provider>
    </ThemeContext.Provider>
  );
}
