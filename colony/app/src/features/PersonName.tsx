import { router } from "expo-router";
import type { ReactNode } from "react";
import { Pressable, Text } from "react-native";

export const openPerson = (societyId: string, id: string) =>
  router.push({ pathname: "/person/[id]", params: { id, societyId } });

const underline = { textDecorationLine: "underline" } as const;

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
    <Text accessibilityRole="link" style={underline} onPress={() => openPerson(societyId, id)}>
      {children}
    </Text>
  );
}

/** The same as a whole row, tall enough for a thumb. ``children`` is Body, Muted or Strong. */
export function PersonRow({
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
    <Pressable
      accessibilityRole="link"
      onPress={() => openPerson(societyId, id)}
      style={{ minHeight: 48, justifyContent: "center" }}
    >
      <Text style={underline}>{children}</Text>
    </Pressable>
  );
}
