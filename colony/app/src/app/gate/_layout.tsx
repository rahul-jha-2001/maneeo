import { Stack } from "expo-router";

import { GateSurface } from "../../features/GateBits";
import { usePalette } from "../../ui/theme";

function GateStack() {
  const palette = usePalette();
  return <Stack screenOptions={{ headerShown: false, contentStyle: { backgroundColor: palette.bg } }} />;
}

export default function GateLayout() {
  return (
    <GateSurface>
      <GateStack />
    </GateSurface>
  );
}
