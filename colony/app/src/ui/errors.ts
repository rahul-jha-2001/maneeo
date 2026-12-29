import { useTranslation } from "react-i18next";

import { ApiError, NetworkError } from "../api/client";
import { en } from "../i18n/en";

/** A plain sentence for what went wrong, in the person's language. */
export function useErrorText() {
  const { t } = useTranslation();
  return (error: unknown): string => {
    if (error instanceof NetworkError) return t("errors.network");
    if (error instanceof ApiError) {
      if (error.code === "already_answered") {
        const who = error.details.decided_by;
        const decision = error.details.decision;
        const what = decision === "refused" ? t("decision.refused") : t("decision.approved");
        return typeof who === "string" && who.trim()
          ? t("errors.already_answered", { who, what })
          : t("errors.already_answered_unnamed", { what });
      }
      if (error.code in en.errors) return t(`errors.${error.code as keyof typeof en.errors}`);
    }
    return t("errors.unknown");
  };
}
