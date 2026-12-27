import { router } from "expo-router";
import type { ReactNode } from "react";
import { Text } from "react-native";

/**
 * A name that opens the person's page. It takes the look of the text around it, so put it inside
 * Body, Muted or Strong, and never inside something else that can be pressed.
 */
export function PersonName({
  societyId,
  id,
  children,
}: {
  societyId: string;
  id: string | null | undefined;
  children: ReactNode;
}) {
  if (!id) return children;
  return (
    <Text
      accessibilityRole="link"
      style={{ textDecorationLine: "underline" }}
      onPress={() => router.push({ pathname: "/person/[id]", params: { id, societyId } })}
    >
      {children}
    </Text>
  );
}
