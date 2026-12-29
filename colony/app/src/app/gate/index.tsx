import { useLocalSearchParams } from "expo-router";

import { GateHomeScreen } from "../../features/GateHomeScreen";
import { useProfiles } from "../../session";

export default function GateRoute() {
  const params = useLocalSearchParams<{ societyId?: string }>();
  const { profile } = useProfiles();
  const societyId = params.societyId ?? profile?.societyId ?? "";
  return <GateHomeScreen societyId={societyId} canGoBack />;
}
