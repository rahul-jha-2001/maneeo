import { useKeepAwake } from "expo-keep-awake";
import { Stack } from "expo-router";
import { StatusBar } from "expo-status-bar";

import { GateProvider } from "../../gate/context";
import { dark, ThemeContext } from "../../ui/theme";

export default function GateLayout() {
  // The guard has to see an answer when it comes, without unlocking the phone.
  useKeepAwake();
  return (
    <ThemeContext.Provider value={dark}>
      <StatusBar style="light" />
      <GateProvider>
        <Stack screenOptions={{ headerShown: false, contentStyle: { backgroundColor: dark.bg } }} />
      </GateProvider>
    </ThemeContext.Provider>
  );
}
