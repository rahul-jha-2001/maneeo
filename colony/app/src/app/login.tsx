import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import { ApiError } from "../api/client";
import { auth } from "../auth";
import { toIndianPhone } from "../auth/AuthProvider";
import i18n, { type Language } from "../i18n";
import { useSession } from "../session";
import { storage } from "../storage";
import { Body, Button, Choices, ErrorText, Field, Screen, Title } from "../ui";
import { useNow } from "../ui/useNow";

export function LanguageChoice() {
  const { i18n: current } = useTranslation();
  return (
    <Choices<Language>
      options={[
        { value: "en", label: "English" },
        { value: "hi", label: "हिन्दी" },
      ]}
      value={current.language === "hi" ? "hi" : "en"}
      onChange={(language) => {
        void i18n.changeLanguage(language);
        void storage.set("language", language);
        void storage.set("language_picked", language);
      }}
    />
  );
}

/** "+919999999999" as "99999 99999". */
const shown = (phone: string) => phone.replace(/^\+91(\d{5})(\d{5})$/, "$1 $2");

export default function Login() {
  const { t } = useTranslation();
  const { signedIn } = useSession();
  const [phone, setPhone] = useState("");
  const [code, setCode] = useState("");
  const [sent, setSent] = useState(false);
  const [error, setError] = useState<unknown>(null);
  const [sentAt, setSentAt] = useState(0);
  const now = useNow();

  async function run(action: () => Promise<void>) {
    setError(null);
    try {
      await action();
    } catch (e) {
      setError(e);
    }
  }

  const send = () =>
    run(async () => {
      const number = toIndianPhone(phone);
      if (!number) throw new ApiError(0, "invalid_phone", "");
      await auth.sendCode(number);
      if (auth.needsCode) {
        setSent(true);
        setSentAt(Date.now());
      } else signedIn();
    });

  const confirm = () =>
    run(async () => {
      await auth.confirm(code.trim());
      signedIn();
    });

  return (
    <Screen>
      <Title>{t("login.title")}</Title>
      <LanguageChoice />
      {sent ? (
        <>
          <Body>{t("login.sentTo", { phone: shown(toIndianPhone(phone) ?? phone) })}</Body>
          <Field label={t("login.code")} value={code} onChangeText={setCode} keyboardType="number-pad" autoComplete="sms-otp" maxLength={6} />
          <Button big label={t("login.enter")} onPress={confirm} disabled={code.trim().length < 6} />
          <Button kind="secondary" label={t("login.again")} onPress={send} disabled={now - sentAt < 30_000} />
          <Button kind="secondary" label={t("login.change")} onPress={() => setSent(false)} />
        </>
      ) : (
        <>
          <Field label={t("login.phone")} value={phone} onChangeText={setPhone} keyboardType="phone-pad" autoComplete="tel" maxLength={15} />
          <Button big label={t("login.send")} onPress={send} />
        </>
      )}
      <ErrorText error={error} />
      <Button kind="secondary" label={t("login.gate")} onPress={() => router.push("/gate-setup")} />
    </Screen>
  );
}
