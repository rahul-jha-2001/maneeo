import { useKeepAwake } from "expo-keep-awake";
import { Stack } from "expo-router";
import { StatusBar } from "expo-status-bar";
import { useEffect, useState } from "react";

import { gatePalette, GateThemeContext, type GateTheme } from "../../features/gateTheme";
import { GateProvider } from "../../gate/context";
import { storage } from "../../storage";
import { light, RoomyContext, ThemeContext } from "../../ui/theme";
import { useNow } from "../../ui/useNow";

export default function GateLayout() {
  // The guard has to see an answer when it comes, without unlocking the phone.
  useKeepAwake();
  const [choice, setChoice] = useState<GateTheme>("auto");
  const palette = gatePalette(choice, useNow(30_000));
  useEffect(() => {
    storage.get("gate_theme").then(
      (saved) => (saved === "day" || saved === "night" ? setChoice(saved) : undefined),
      () => undefined,
    );
  }, []);
  const choose = (next: GateTheme) => {
    setChoice(next);
    void storage.set("gate_theme", next);
  };
  return (
    <GateThemeContext.Provider value={{ choice, choose }}>
      <ThemeContext.Provider value={palette}>
        <StatusBar style={palette === light ? "dark" : "light"} />
        <RoomyContext.Provider value>
          <GateProvider>
            <Stack screenOptions={{ headerShown: false, contentStyle: { backgroundColor: palette.bg } }} />
          </GateProvider>
        </RoomyContext.Provider>
      </ThemeContext.Provider>
    </GateThemeContext.Provider>
  );
}
