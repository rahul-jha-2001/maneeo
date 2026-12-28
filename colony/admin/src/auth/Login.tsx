import { zodResolver } from "@hookform/resolvers/zod";
import { useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { pickLanguage } from "../i18n";
import { Field, FormError, SubmitButton } from "../ui/form";
import { normalizePhone } from "./phone";
import type { AuthProvider } from "./types";

const phoneSchema = z.object({
  phone: z.string().refine((value) => normalizePhone(value) !== null, "errors.badPhone"),
});
const codeSchema = z.object({ code: z.string().regex(/^\d{6}$/, "errors.badCode") });

export function Login({ auth }: { auth: AuthProvider }) {
  const { t, i18n } = useTranslation();
  const [confirm, setConfirm] = useState<((code: string) => Promise<void>) | null>(null);
  const [failed, setFailed] = useState<string | null>(null);
  const phoneForm = useForm({ resolver: zodResolver(phoneSchema), defaultValues: { phone: "" } });
  const codeForm = useForm({ resolver: zodResolver(codeSchema), defaultValues: { code: "" } });

  const send = phoneForm.handleSubmit(async ({ phone }) => {
    setFailed(null);
    try {
      const next = await auth.sendCode(normalizePhone(phone) ?? phone);
      setConfirm(() => next);
    } catch {
      setFailed("login.sendFailed");
    }
  });
  const verify = codeForm.handleSubmit(async ({ code }) => {
    setFailed(null);
    try {
      await confirm?.(code);
    } catch {
      setFailed("login.codeFailed");
    }
  });

  return (
    <main className="login">
      <div className="panel login-card">
        <div className="languages">
          {(
            [
              ["en", "English"],
              ["hi", "हिन्दी"],
            ] as const
          ).map(([code, name]) => (
            <button
              key={code}
              type="button"
              lang={code}
              className="toggle"
              aria-pressed={i18n.language === code}
              onClick={() => pickLanguage(code)}
            >
              {name}
            </button>
          ))}
        </div>
        <h1>Maneeo Colony</h1>
        <p>{t("login.intro")}</p>
        {confirm === null ? (
          <form onSubmit={send} noValidate>
            <Field
              label={t("common.phone")}
              hint={t("login.phoneHint")}
              error={phoneForm.formState.errors.phone?.message}
            >
              <input type="tel" autoComplete="tel" {...phoneForm.register("phone")} />
            </Field>
            <SubmitButton busy={phoneForm.formState.isSubmitting} busyText={t("common.loading")}>
              {t("login.send")}
            </SubmitButton>
          </form>
        ) : (
          <form onSubmit={verify} noValidate>
            <Field label={t("login.code")} error={codeForm.formState.errors.code?.message}>
              <input inputMode="numeric" autoComplete="one-time-code" {...codeForm.register("code")} />
            </Field>
            <SubmitButton busy={codeForm.formState.isSubmitting} busyText={t("common.loading")}>
              {t("login.verify")}
            </SubmitButton>
            <button type="button" className="link" onClick={() => setConfirm(null)}>
              {t("login.changeNumber")}
            </button>
          </form>
        )}
        <FormError message={failed ? t(failed) : null} />
        <div id="recaptcha" />
      </div>
    </main>
  );
}
