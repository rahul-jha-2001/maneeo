import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert } from "react-native";

import { auth } from "../../auth";
import type { Language } from "../../i18n";
import { useSend } from "../../features/api";
import { Header } from "../../features/TopBar";
import { stopPush } from "../../push";
import { api, useProfiles, useSession } from "../../session";
import { Body, Button, Choices, ErrorText, Field, Muted, Screen } from "../../ui";

export default function Profile() {
  const { t } = useTranslation();
  const { me } = useProfiles();
  const { logout, forget } = useSession();
  const [name, setName] = useState<string | null>(null);
  const update = useSend((body: { name?: string; language?: Language }) =>
    api("/api/me", { method: "PATCH", body }),
  );
  const remove = useSend(async () => {
    await api("/api/me", { method: "DELETE" });
    // The server has already dropped the push registration with the account.
    await stopPush(api).catch(() => undefined);
    await auth.deleteLogin().catch(() => undefined);
    await forget();
  });

  return (
    <Screen>
      <Header title={t("profile.title")} />
      <Muted>{me?.user.phone}</Muted>
      <Field label={t("profile.name")} value={name ?? me?.user.name ?? ""} onChangeText={setName} maxLength={120} />
      <Button label={t("common.save")} disabled={!name?.trim()} onPress={() => update.mutateAsync({ name: name!.trim() }).catch(() => undefined)} />
      <Body>{t("profile.language")}</Body>
      <Choices<Language>
        options={[
          { value: "en", label: "English" },
          { value: "hi", label: "हिन्दी" },
        ]}
        value={me?.user.language ?? "en"}
        onChange={(language) => update.mutate({ language })}
      />
      <Button kind="secondary" label={t("profile.logout")} onPress={logout} />
      <Button
        kind="danger"
        label={t("profile.delete")}
        onPress={() =>
          Alert.alert(t("profile.delete"), t("profile.deleteWarn"), [
            { text: t("common.cancel"), style: "cancel" },
            { text: t("profile.delete"), style: "destructive", onPress: () => remove.mutate() },
          ])
        }
      />
      <ErrorText error={update.error ?? remove.error} />
    </Screen>
  );
}
