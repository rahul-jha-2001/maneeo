import { useQueryClient } from "@tanstack/react-query";
import { router, Stack } from "expo-router";
import { useEffect } from "react";
import { useTranslation } from "react-i18next";

import { startPush, type PushLink } from "../../push";
import { api, useMeQuery, useSession } from "../../session";
import { Button, Loadable, Screen } from "../../ui";

const pathnames = { visit: "/visit/[id]", request: "/requests/[id]" } as const;

export default function AppLayout() {
  const { t } = useTranslation();
  const { logout } = useSession();
  const client = useQueryClient();
  const me = useMeQuery();
  const ready = me.data !== undefined;

  useEffect(() => {
    if (!ready) return;
    let stop = () => {};
    let cancelled = false;
    const open = (link: PushLink) =>
      router.push({
        pathname: pathnames[link.screen],
        params: { id: link.id, societyId: link.societyId },
      });
    startPush(api, open, (link) => {
      void client.invalidateQueries();
      // A visitor cannot wait; anything else can stay where it is.
      if (link.screen === "visit") open(link);
    }).then(
      (remove) => {
        if (cancelled) remove();
        else stop = remove;
      },
      () => undefined,
    );
    return () => {
      cancelled = true;
      stop();
    };
  }, [ready, client]);

  if (!ready)
    return (
      <Screen>
        <Loadable query={me}>{null}</Loadable>
        {me.error ? <Button kind="secondary" label={t("profile.logout")} onPress={logout} /> : null}
      </Screen>
    );
  return <Stack screenOptions={{ headerShown: false }} />;
}
