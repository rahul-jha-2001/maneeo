import { Baloo2_700Bold } from "@expo-google-fonts/baloo-2/700Bold";
import { Mukta_400Regular } from "@expo-google-fonts/mukta/400Regular";
import { Mukta_700Bold } from "@expo-google-fonts/mukta/700Bold";
import MaterialCommunityIcons from "@expo/vector-icons/MaterialCommunityIcons";
import { QueryClient, QueryClientProvider, focusManager } from "@tanstack/react-query";
import { StatusBar } from "expo-status-bar";
import { useFonts } from "expo-font";
import { Stack } from "expo-router";
import { useEffect, useState } from "react";
import { AppState, ActivityIndicator, View } from "react-native";
import { SafeAreaProvider } from "react-native-safe-area-context";

import { ApiError } from "../api/client";
import "../i18n";
import { SessionProvider, useSession } from "../session";
import { light } from "../ui/theme";

function Routes() {
  const { mode } = useSession();
  if (mode === "loading")
    return (
      <View style={{ flex: 1, justifyContent: "center", backgroundColor: light.bg }}>
        <ActivityIndicator size="large" color={light.accent} />
      </View>
    );
  return (
    <Stack screenOptions={{ headerShown: false }}>
      {/* A gate phone has these screens and nothing else. */}
      <Stack.Protected guard={mode === "gate"}>
        <Stack.Screen name="gate" />
      </Stack.Protected>
      <Stack.Protected guard={mode === "signedIn"}>
        <Stack.Screen name="(app)" />
      </Stack.Protected>
      <Stack.Protected guard={mode === "signedOut"}>
        <Stack.Screen name="login" />
      </Stack.Protected>
      <Stack.Protected guard={mode !== "signedIn"}>
        <Stack.Screen name="gate-setup" />
      </Stack.Protected>
    </Stack>
  );
}

export default function RootLayout() {
  const [fontsLoaded, fontError] = useFonts({
    Baloo2_700Bold,
    Mukta_400Regular,
    Mukta_700Bold,
    ...MaterialCommunityIcons.font,
  });
  const [client] = useState(
    () =>
      new QueryClient({
        defaultOptions: {
          queries: {
            // A "no" from the server will not change by asking again.
            retry: (count, error) => !(error instanceof ApiError && error.status < 500) && count < 2,
          },
        },
      }),
  );
  useEffect(() => {
    const sub = AppState.addEventListener("change", (s) => focusManager.setFocused(s === "active"));
    return () => sub.remove();
  }, []);
  if (!fontsLoaded && !fontError) return null;
  return (
    <SafeAreaProvider>
      {/* The app is always light; the gate screens set their own. */}
      <StatusBar style="dark" />
      <QueryClientProvider client={client}>
        <SessionProvider>
          <Routes />
        </SessionProvider>
      </QueryClientProvider>
    </SafeAreaProvider>
  );
}
