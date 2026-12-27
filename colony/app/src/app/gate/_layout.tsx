import { Stack } from "expo-router";
import { StatusBar } from "expo-status-bar";

import { GateProvider } from "../../gate/context";
import { dark, ThemeContext } from "../../ui/theme";

export default function GateLayout() {
  return (
    <ThemeContext.Provider value={dark}>
      <StatusBar style="light" />
      <GateProvider>
        <Stack screenOptions={{ headerShown: false, contentStyle: { backgroundColor: dark.bg } }} />
      </GateProvider>
    </ThemeContext.Provider>
  );
}
