import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert, View } from "react-native";

import type { BlockedUser } from "../../api/types";
import { auth } from "../../auth";
import type { Language } from "../../i18n";
import { useGet, useSend } from "../../features/api";
import { Header, NavBar } from "../../features/TopBar";
import { stopPush } from "../../push";
import { api, useProfiles, useSession } from "../../session";
import { Body, Button, Choices, ErrorText, Field, Muted, Row, Screen } from "../../ui";

export default function Profile() {
  const { t } = useTranslation();
  const { me, profile } = useProfiles();
  const { logout, forget } = useSession();
  const [name, setName] = useState<string | null>(null);
  const update = useSend((body: { name?: string; language?: Language }) =>
    api("/api/me", { method: "PATCH", body }),
  );
  const blocked = useGet<BlockedUser[]>("/api/me/blocked-users");
  const unblock = useSend((id: string) => api(`/api/me/blocked-users/${id}`, { method: "DELETE" }));
  const remove = useSend(async () => {
    await api("/api/me", { method: "DELETE" });
    // The server has already dropped the push registration with the account.
    await stopPush(api).catch(() => undefined);
    await auth.deleteLogin().catch(() => undefined);
    await forget();
  });

  return (
    <Screen top={<Header tab title={t("profile.title")} />} bottom={<NavBar />}>
      <Muted>{me?.user.phone}</Muted>
      {me && profile ? (
        <Button
          kind="secondary"
          label={t("profile.myPage")}
          onPress={() =>
            router.push({ pathname: "/person/[id]", params: { id: me.user.id, societyId: profile.societyId } })
          }
        />
      ) : null}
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
      {blocked.data?.length ? <Body>{t("chat.blockedPeople")}</Body> : null}
      {blocked.data?.map((person) => (
        <Row key={person.user_id}>
          <Body style={{ flex: 1 }}>{person.name}</Body>
          <Button
            kind="secondary"
            label={t("chat.unblock")}
            onPress={() => unblock.mutateAsync(person.user_id).catch(() => undefined)}
          />
        </Row>
      ))}
      <Button kind="secondary" label={t("profile.logout")} onPress={logout} />
      {/* Kept away from Log out, so one is not pressed for the other. */}
      <View style={{ height: 24 }} />
      <Button
        kind="destructive"
        label={t("profile.delete")}
        onPress={() =>
          Alert.alert(t("profile.delete"), t("profile.deleteWarn"), [
            { text: t("common.cancel"), style: "cancel" },
            { text: t("profile.delete"), style: "destructive", onPress: () => remove.mutate() },
          ])
        }
      />
      <ErrorText error={update.error ?? remove.error ?? unblock.error} />
    </Screen>
  );
}
