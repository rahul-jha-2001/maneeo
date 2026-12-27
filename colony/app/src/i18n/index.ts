import { getLocales } from "expo-localization";
import { createInstance } from "i18next";
import { initReactI18next } from "react-i18next";

import { en } from "./en";
import { hi } from "./hi";

export type Language = "en" | "hi";

export function deviceLanguage(): Language {
  return getLocales()[0]?.languageCode === "hi" ? "hi" : "en";
}

const i18n = createInstance();

void i18n.use(initReactI18next).init({
  resources: { en: { translation: en }, hi: { translation: hi } },
  lng: deviceLanguage(),
  fallbackLng: "en",
  interpolation: { escapeValue: false },
});

export default i18n;
