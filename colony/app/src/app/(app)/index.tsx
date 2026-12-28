import { useQueryClient } from "@tanstack/react-query";
import { router } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";

import type { Profile } from "../../home/profiles";
import { useGet } from "../../features/api";
import { AccountantHome } from "../../features/Dues";
import { NoticeStrip } from "../../features/Notices";
import { HomeActions, ResidentHome, WaitingVisitors } from "../../features/ResidentHome";
import { OfficeHome, SecretaryHome, WorkerHome } from "../../features/StaffHome";
import { NavBar } from "../../features/TopBar";
import { useProfiles, useSession } from "../../session";
import { Body, Button, Choices, Row, Screen, Title } from "../../ui";

export default function Home() {
  const { t } = useTranslation();
  const client = useQueryClient();
  const { profiles, profile } = useProfiles();
  const { setProfileKey } = useSession();
  const [switching, setSwitching] = useState(false);
  const unread = useGet<{ unread: number }>("/api/me/notifications/unread", undefined, 30000);

  const name = (p: Profile) =>
    `${p.societyName} · ${
      p.kind === "resident"
        ? p.flat.label
        : p.kind === "guard"
          ? t("gate.setupTitle")
          : t(`home.${p.kind}`)
    }`;

  return (
    <Screen
      onRefresh={() => void client.invalidateQueries()}
      top={
        <>
          <Row>
            {/* The minimum width sends the buttons to a second line before the name is squeezed. */}
            <Title style={{ flex: 1, minWidth: 180 }}>{profile ? name(profile) : t("login.title")}</Title>
            <Button
              kind="secondary"
              label={unread.data?.unread ? t("home.unread", { count: unread.data.unread }) : t("home.notifications")}
              onPress={() => router.push("/notifications")}
            />
            {profiles.length > 1 ? (
              <Button kind="secondary" label={t("home.switch")} onPress={() => setSwitching(!switching)} />
            ) : null}
          </Row>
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
    >
      {profile?.kind === "resident" ? (
        <>
          <WaitingVisitors key={`waiting-${profile.key}`} societyId={profile.societyId} flat={profile.flat} />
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
      {profile?.kind === "guard" ? <Body>{t("home.guardOnly")}</Body> : null}
    </Screen>
  );
}
