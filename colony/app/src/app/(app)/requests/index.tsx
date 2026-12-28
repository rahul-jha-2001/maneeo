import { router, useLocalSearchParams } from "expo-router";
import { useTranslation } from "react-i18next";

import { RequestList } from "../../../features/StaffHome";
import { Header, NavBar } from "../../../features/TopBar";
import { Screen } from "../../../ui";

export default function MyRequests() {
  const { t } = useTranslation();
  const { societyId } = useLocalSearchParams<{ societyId: string }>();
  return (
    <Screen
      top={<Header tab title={t("home.requests")} />}
      bottom={<NavBar />}
      fab={{
        icon: "plus",
        label: t("home.raise"),
        onPress: () => router.push({ pathname: "/requests/new", params: { societyId } }),
      }}
    >
      <RequestList societyId={societyId} query={{ view: "mine" }} />
    </Screen>
  );
}
