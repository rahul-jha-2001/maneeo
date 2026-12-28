import { router, usePathname, type Href } from "expo-router";
import type { ReactNode } from "react";
import { useTranslation } from "react-i18next";
import { Pressable, StyleSheet, Text, View } from "react-native";

import { can } from "../home/access";
import { useProfiles } from "../session";
import { Icon, IconButton, Title, type IconName } from "../ui";
import { radius, type, usePalette } from "../ui/theme";

/** Pages of the bar at the bottom have no Back: the bar is the way around. */
export function Header({
  title,
  action,
  tab,
  onBack,
}: {
  title: string;
  action?: ReactNode;
  tab?: boolean;
  onBack?: () => void;
}) {
  const { t } = useTranslation();
  const back = onBack ?? (() => (router.canGoBack() ? router.back() : router.replace("/")));
  return (
    <View style={[styles.header, !tab && styles.withBack]}>
      {tab ? null : <IconButton icon="arrow-left" label={t("common.back")} onPress={back} />}
      <Title style={{ flex: 1 }}>{title}</Title>
      {action}
    </View>
  );
}

type Place = "/" | "/visits" | "/requests" | "/register" | "/chat" | "/profile";

/** Outlined, and filled for the page that is open. */
const ICONS: Record<Place, [IconName, IconName]> = {
  "/": ["home-variant-outline", "home-variant"],
  "/visits": ["boom-gate-outline", "boom-gate"],
  "/requests": ["wrench-outline", "wrench"],
  "/register": ["boom-gate-outline", "boom-gate"],
  "/chat": ["message-text-outline", "message-text"],
  "/profile": ["account-circle-outline", "account-circle"],
};

/** The places always in reach: five for a resident, Home, Chat and Me for staff. */
export function NavBar() {
  const { t } = useTranslation();
  const p = usePalette();
  const here = usePathname();
  const { me, profile } = useProfiles();
  if (!profile) return null;
  const { societyId } = profile;
  const items: { label: string; path: Place }[] =
    profile.kind === "resident"
      ? [
          { label: t("home.home"), path: "/" },
          { label: t("home.gate"), path: "/visits" },
          { label: t("home.help"), path: "/requests" },
          { label: t("home.chat"), path: "/chat" },
          { label: t("home.profile"), path: "/profile" },
        ]
      : [
          { label: t("home.home"), path: "/" },
          // By what the person may do in this society, whichever of their jobs is on screen.
          ...(can(me, societyId, "gate") ? [{ label: t("home.entries"), path: "/register" as const }] : []),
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
            style={styles.tab}
          >
            <View style={[styles.pill, on && { backgroundColor: p.soft }]}>
              <Icon name={ICONS[path][on ? 1 : 0]} size={24} color={on ? p.onSoft : p.muted} />
            </View>
            <Text
              numberOfLines={1}
              adjustsFontSizeToFit
              style={[styles.label, { color: on ? p.onSoft : p.muted }]}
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
  header: { flexDirection: "row", alignItems: "center", gap: 4, minHeight: 48 },
  // The arrow's own room lines it up with the edge of the page.
  withBack: { marginLeft: -12 },
  bar: { flexDirection: "row", paddingHorizontal: 4, paddingVertical: 6, borderTopWidth: 1 },
  tab: { flex: 1, minHeight: 52, alignItems: "center", justifyContent: "center", gap: 2 },
  pill: { width: 56, height: 30, borderRadius: radius.full, alignItems: "center", justifyContent: "center" },
  label: { fontFamily: type.bold, fontSize: 13, lineHeight: 19 },
});
