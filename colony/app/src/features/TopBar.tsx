import { router, usePathname, type Href } from "expo-router";
import type { ReactNode } from "react";
import { useTranslation } from "react-i18next";
import { Pressable, StyleSheet, Text, View } from "react-native";

import { useProfiles } from "../session";
import { Button, Row, Title } from "../ui";
import { radius, type, usePalette } from "../ui/theme";

export function Header({ title, action }: { title: string; action?: ReactNode }) {
  const { t } = useTranslation();
  return (
    <Row>
      <Button kind="secondary" label={t("common.back")} onPress={() => (router.canGoBack() ? router.back() : router.replace("/"))} />
      <Title style={{ flex: 1 }}>{title}</Title>
      {action}
    </Row>
  );
}

type Place = "/" | "/visits" | "/requests" | "/chat" | "/profile";

/** Home, Gate, Help, Chat, Me: the resident's five places. Nothing for anyone else. */
export function ResidentBar() {
  const { t } = useTranslation();
  const p = usePalette();
  const here = usePathname();
  const { profile } = useProfiles();
  if (profile?.kind !== "resident") return null;
  const { societyId } = profile;
  const items: { label: string; path: Place }[] = [
    { label: t("home.home"), path: "/" },
    { label: t("home.gate"), path: "/visits" },
    { label: t("home.help"), path: "/requests" },
    { label: t("home.chat"), path: "/chat" },
    { label: t("home.profile"), path: "/profile" },
  ];
  return (
    <View style={[styles.bar, { borderColor: p.line, backgroundColor: p.card }]}>
      {items.map(({ label, path }) => {
        const on = path === here;
        const href: Href =
          path === "/" || path === "/profile" ? path : { pathname: path, params: { societyId } };
        return (
          <Pressable
            key={path}
            accessibilityRole="tab"
            accessibilityState={{ selected: on }}
            // Never more than one place above Home, so Back always leads there.
            onPress={() => {
              if (path === "/") router.dismissTo(href);
              else if (here === "/") router.push(href);
              else router.replace(href);
            }}
            style={[styles.tab, on && { backgroundColor: p.soft }]}
          >
            <Text
              numberOfLines={1}
              adjustsFontSizeToFit
              style={[styles.label, { color: on ? p.onSoft : p.text }]}
            >
              {label}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  bar: { flexDirection: "row", gap: 4, padding: 6, borderTopWidth: 1 },
  tab: {
    flex: 1,
    minHeight: 48,
    paddingHorizontal: 4,
    borderRadius: radius.full,
    alignItems: "center",
    justifyContent: "center",
  },
  label: { fontFamily: type.bold, fontSize: 16 },
});
