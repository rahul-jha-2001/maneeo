import { useQueryClient } from "@tanstack/react-query";
import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { StyleSheet, View } from "react-native";

import type { Profile } from "../../home/profiles";
import { useGet } from "../../features/api";
import { AccountantHome } from "../../features/Dues";
import { GateSurface } from "../../features/GateBits";
import { GateHomeScreen } from "../../features/GateHomeScreen";
import { NoticeStrip } from "../../features/Notices";
import { HomeActions, ResidentHome, WaitingVisitors } from "../../features/ResidentHome";
import { OfficeHome, SecretaryHome, WorkerHome } from "../../features/StaffHome";
import { NavBar } from "../../features/TopBar";
import { useProfiles, useSession } from "../../session";
import { Body, Button, Choices, IconButton, Muted, Screen, Title } from "../../ui";

export default function Home() {
  const { t } = useTranslation();
  const client = useQueryClient();
  const { me, profiles, profile } = useProfiles();
  const { setProfileKey } = useSession();
  const [switching, setSwitching] = useState(false);
  const unread = useGet<{ unread: number }>("/api/me/notifications/unread", undefined, 30000);

  if (profile?.kind === "guard") {
    return (
      <GateSurface>
        <GateHomeScreen
          societyId={profile.societyId}
          profiles={profiles}
          currentProfile={profile}
          onSwitchProfile={setProfileKey}
        />
      </GateSurface>
    );
  }

  const place = (p: Profile) => (p.kind === "resident" ? p.flat.label : t(`home.${p.kind}`));
  const name = (p: Profile) => `${p.societyName} · ${place(p)}`;
  const raises = profile?.kind === "office" || profile?.kind === "worker" || profile?.kind === "secretary";
  const societyFlats =
    profile?.kind === "resident"
      ? (me?.societies.find((s) => s.id === profile.societyId)?.flats ?? [profile.flat])
      : [];

  return (
    <Screen
      onRefresh={() => void client.invalidateQueries()}
      top={
        <>
          <View style={styles.head}>
            <View style={styles.name}>
              <Title numberOfLines={1}>{profile ? place(profile) : t("login.title")}</Title>
              {profile ? <Muted numberOfLines={1}>{profile.societyName}</Muted> : null}
            </View>
            {profiles.length > 1 ? (
              <IconButton icon="swap-horizontal" label={t("home.switch")} onPress={() => setSwitching(!switching)} />
            ) : null}
            <IconButton
              icon="bell-outline"
              count={unread.data?.unread}
              label={unread.data?.unread ? t("home.unread", { count: unread.data.unread }) : t("home.notifications")}
              onPress={() => router.push("/notifications")}
            />
          </View>
          {switching ? (
            <Choices
              options={profiles.map((p) => ({ value: p.key, label: name(p) }))}
              value={profile?.key ?? null}
              onChange={(key) => {
                setProfileKey(key);
                setSwitching(false);
              }}
            />
          ) : null}
        </>
      }
      bottom={<NavBar />}
      fab={
        raises
          ? {
              icon: "plus",
              label: t("home.raise"),
              onPress: () => router.push({ pathname: "/requests/new", params: { societyId: profile.societyId } }),
            }
          : undefined
      }
    >
      {profile?.kind === "resident" ? (
        <>
          <WaitingVisitors
            key={`waiting-${profile.societyId}`}
            societyId={profile.societyId}
            flats={societyFlats}
          />
          <HomeActions societyId={profile.societyId} flat={profile.flat} />
        </>
      ) : null}
      {profile ? <NoticeStrip societyId={profile.societyId} /> : null}
      {!profile ? (
        <>
          <Body>{t("home.noAccess")}</Body>
          {/* No bar without a place in a society, and logging out is under Me. */}
          <Button kind="secondary" label={t("home.profile")} onPress={() => router.push("/profile")} />
        </>
      ) : null}
      {profile?.kind === "resident" ? (
        <ResidentHome key={profile.key} societyId={profile.societyId} flat={profile.flat} />
      ) : null}
      {profile?.kind === "office" ? <OfficeHome key={profile.key} societyId={profile.societyId} /> : null}
      {profile?.kind === "worker" ? <WorkerHome key={profile.key} societyId={profile.societyId} /> : null}
      {profile?.kind === "secretary" ? <SecretaryHome key={profile.key} societyId={profile.societyId} /> : null}
      {profile?.kind === "accountant" ? <AccountantHome key={profile.key} societyId={profile.societyId} /> : null}
    </Screen>
  );
}

const styles = StyleSheet.create({
  head: { flexDirection: "row", alignItems: "center", marginRight: -8 },
  name: { flex: 1 },
});
