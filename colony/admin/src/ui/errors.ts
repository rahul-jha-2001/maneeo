import type { TFunction } from "i18next";

import { ApiError } from "../api/client";
import i18n from "../i18n";

export function errorText(t: TFunction, error: unknown): string {
  if (error instanceof ApiError) {
    const key = `apiErrors.${error.code}`;
    if (i18n.exists(key)) return t(key);
    // The server writes plain English messages.
    if (error.status < 500 && error.message) return error.message;
  }
  return t("apiErrors.server_error");
}
