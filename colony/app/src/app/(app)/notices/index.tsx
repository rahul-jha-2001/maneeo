import { router, useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";

import type { NoticeOut } from "../../../api/types";
import { usePages } from "../../../features/api";
import { NoticeCard } from "../../../features/Notices";
import { Header } from "../../../features/TopBar";
import { can } from "../../../home/access";
import { useProfiles } from "../../../session";
import { Button, Loadable, Screen } from "../../../ui";

export default function Notices() {
  const { t } = useTranslation();
  const { societyId } = useLocalSearchParams<{ societyId: string }>();
  const { me } = useProfiles();
  const list = usePages<NoticeOut>(`/api/societies/${societyId}/notices`);
  const canPost = me?.societies
    .find((s) => s.id === societyId)
    ?.roles.some((r) => can(me, societyId, "notices", r.block_id));
  return (
    <Screen onRefresh={() => void list.refetch()}>
      <Header title={t("notice.title")} />
      {canPost ? (
        <Button
          label={t("notice.new")}
          onPress={() => router.push({ pathname: "/notices/new", params: { societyId } })}
        />
      ) : null}
      <Loadable query={list} empty={!list.items.length}>
        {list.items.map((n) => (
          <NoticeCard key={n.id} societyId={societyId} notice={n} />
        ))}
        {list.hasNextPage ? (
          <Button kind="secondary" label={t("common.more")} onPress={() => list.fetchNextPage()} />
        ) : null}
      </Loadable>
    </Screen>
  );
}
