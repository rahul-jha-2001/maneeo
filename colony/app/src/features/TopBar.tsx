import { router, type Href } from "expo-router";
import { useTranslation } from "react-i18next";
import { View } from "react-native";

import { Button, Row, Title } from "../ui";

export function Header({ title }: { title: string }) {
  const { t } = useTranslation();
  return (
    <Row>
      <Button kind="secondary" label={t("common.back")} onPress={() => (router.canGoBack() ? router.back() : router.replace("/"))} />
      <Title style={{ flexShrink: 1 }}>{title}</Title>
    </Row>
  );
}

/** Home, Gate, Help, Chat, Me: the resident's five places. */
export function ResidentBar({ societyId }: { societyId: string }) {
  const { t } = useTranslation();
  const items: { label: string; href: Href }[] = [
    { label: t("home.home"), href: "/" },
    { label: t("home.gate"), href: { pathname: "/visits", params: { societyId } } },
    { label: t("home.help"), href: { pathname: "/requests", params: { societyId } } },
    { label: t("home.chat"), href: { pathname: "/chat", params: { societyId } } },
    { label: t("home.profile"), href: "/profile" },
  ];
  return (
    <View style={{ flexDirection: "row", gap: 6, padding: 8 }}>
      {items.map((item) => (
        <View key={item.label} style={{ flex: 1 }}>
          <Button kind="secondary" label={item.label} onPress={() => router.navigate(item.href)} />
        </View>
      ))}
    </View>
  );
}
