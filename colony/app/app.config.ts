import { existsSync } from "node:fs";
import { join } from "node:path";

import type { ExpoConfig } from "expo/config";

// The Firebase files are not committed. Without them the app still builds, with no phone login or push.
const android = existsSync(join(__dirname, "google-services.json"));
const ios = existsSync(join(__dirname, "GoogleService-Info.plist"));
const api = process.env.EXPO_PUBLIC_API_URL ?? "";

const config: ExpoConfig = {
  name: "Maneeo Colony",
  slug: "maneeo-colony",
  scheme: "maneeocolony",
  version: "1.0.0",
  orientation: "portrait",
  icon: "./assets/icon.png",
  userInterfaceStyle: "light",
  ios: {
    bundleIdentifier: "shop.maneeo.colony",
    supportsTablet: false,
    ...(ios ? { googleServicesFile: "./GoogleService-Info.plist" } : {}),
    entitlements: { "com.apple.developer.usernotifications.time-sensitive": true },
  },
  android: {
    package: "shop.maneeo.colony",
    // A restored backup would bring back old gate entry numbers.
    allowBackup: false,
    ...(android ? { googleServicesFile: "./google-services.json" } : {}),
    adaptiveIcon: {
      backgroundColor: "#F7F3E9",
      foregroundImage: "./assets/android-icon-foreground.png",
      monochromeImage: "./assets/android-icon-monochrome.png",
    },
  },
  plugins: [
    "expo-router",
    "expo-sqlite",
    "expo-secure-store",
    "expo-localization",
    "expo-font",
    "expo-notifications",
    [
      "expo-camera",
      { cameraPermission: "Used to take photos and scan the gate set-up code.", recordAudioAndroid: false },
    ],
    [
      "expo-image-picker",
      {
        cameraPermission: "Used to take photos and scan the gate set-up code.",
        photosPermission: "Used to add photos to a service request.",
        microphonePermission: false,
      },
    ],
    [
      "expo-build-properties",
      {
        android: {
          // Plain http is only for a local development server.
          usesCleartextTraffic: api.startsWith("http://"),
          // Firebase's Android libraries are built with 2.4; React Native's own default cannot read them.
          kotlinVersion: "2.4.0",
        },
        ios: {
          useFrameworks: "static",
          forceStaticLinking: ["RNFBApp", "RNFBAuth", "RNFBMessaging"],
        },
      },
    ],
    ...(android || ios
      ? ["@react-native-firebase/app", "@react-native-firebase/auth", "@react-native-firebase/messaging"]
      : []),
  ],
};

export default config;
