import type * as Messaging from "@react-native-firebase/messaging";
import { randomUUID } from "expo-crypto";
import {
  AndroidImportance,
  AndroidNotificationVisibility,
  requestPermissionsAsync,
  setNotificationChannelAsync,
} from "expo-notifications";
import { Platform } from "react-native";

import type { Api } from "./api/client";
import { storage } from "./storage";

const SCREENS = ["visit", "request", "notice", "chat", "dues"] as const;

export type PushLink = { screen: (typeof SCREENS)[number]; societyId: string; id: string };

export function parseLink(data: Record<string, unknown> | undefined): PushLink | null {
  const { society_id: societyId, id } = data ?? {};
  const screen = SCREENS.find((s) => s === data?.screen);
  if (!screen || typeof id !== "string" || typeof societyId !== "string") return null;
  return { screen, societyId, id };
}

function load() {
  try {
    const lib = require("@react-native-firebase/messaging") as typeof Messaging;
    return { lib, messaging: lib.getMessaging() };
  } catch {
    return null;
  }
}

async function installationId(): Promise<string> {
  let id = await storage.get("installation_id");
  if (!id) {
    id = randomUUID();
    await storage.set("installation_id", id);
  }
  return id;
}

async function createChannels() {
  if (Platform.OS !== "android") return;
  await setNotificationChannelAsync("visitors", {
    name: "Visitors at the gate",
    importance: AndroidImportance.MAX,
    // No "sound": Android then uses the phone's own notification sound.
    vibrationPattern: [0, 500, 500, 500],
    lockscreenVisibility: AndroidNotificationVisibility.PUBLIC,
  });
  await setNotificationChannelAsync("urgent_notices", {
    name: "Urgent notices",
    importance: AndroidImportance.HIGH,
  });
  await setNotificationChannelAsync("chat", {
    name: "Chat",
    importance: AndroidImportance.DEFAULT,
  });
  await setNotificationChannelAsync("general", {
    name: "General",
    importance: AndroidImportance.DEFAULT,
  });
}

/** Registers this phone for push and listens for taps. Returns a function that stops. */
export async function startPush(
  api: Api,
  onOpen: (link: PushLink) => void,
  onArrive: (link: PushLink) => void,
): Promise<() => void> {
  await createChannels();
  await requestPermissionsAsync();
  const push = load();
  if (!push) return () => undefined;
  const { lib, messaging } = push;
  const id = await installationId();
  const send = (token: string) =>
    api(`/api/me/push-devices/${id}`, {
      method: "PUT",
      body: { platform: Platform.OS === "ios" ? "ios" : "android", fcm_token: token },
    });
  const open = (message: { data?: Record<string, unknown> } | null) => {
    const link = parseLink(message?.data);
    if (link) onOpen(link);
  };
  const stops = [
    lib.onNotificationOpenedApp(messaging, open),
    lib.onTokenRefresh(messaging, (token) => void send(token).catch(() => undefined)),
    // The system shows nothing while the app is open, so the app reacts itself.
    lib.onMessage(messaging, (message) => {
      const link = parseLink(message.data);
      if (link) onArrive(link);
    }),
  ];
  open(await lib.getInitialNotification(messaging));
  // Without internet the token is sent the next time the app starts.
  await lib
    .getToken(messaging)
    .then(send)
    .catch(() => undefined);
  return () => stops.forEach((stop) => stop());
}

export async function stopPush(api: Api): Promise<void> {
  const id = await installationId();
  // Drop the token even if the server cannot be told: the next person gets a new one.
  try {
    await api(`/api/me/push-devices/${id}`, { method: "DELETE" });
  } finally {
    const push = load();
    if (push) await push.lib.deleteToken(push.messaging);
  }
}
