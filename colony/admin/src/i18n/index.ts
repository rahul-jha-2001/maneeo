import i18n from "i18next";
import { initReactI18next } from "react-i18next";

import { en } from "./en";
import { hi } from "./hi";

/** The language last used here, so the login page speaks it too. */
const KEY = "language";
const remembered = () => {
  try {
    return window.localStorage.getItem(KEY) === "hi" ? "hi" : "en";
  } catch {
    return "en";
  }
};

void i18n.use(initReactI18next).init({
  resources: { en: { translation: en }, hi: { translation: hi } },
  lng: remembered(),
  fallbackLng: "en",
  interpolation: { escapeValue: false },
});

i18n.on("languageChanged", (language) => {
  document.documentElement.lang = language;
  try {
    window.localStorage.setItem(KEY, language);
  } catch {
    // Private windows may refuse to keep it.
  }
});

document.documentElement.lang = i18n.language;

export default i18n;
