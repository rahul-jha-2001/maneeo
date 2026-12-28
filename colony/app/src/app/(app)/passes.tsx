import { randomUUID } from "expo-crypto";
import { useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert, Keyboard, Share } from "react-native";

import type { PassOut } from "../../api/types";
import { useGet, useSend } from "../../features/api";
import { formatTime } from "../../features/format";
import { Header } from "../../features/TopBar";
import { api, useProfiles } from "../../session";
import { Body, Button, Card, Chip, Choices, ErrorText, Field, Loadable, Muted, Row, Screen, Title } from "../../ui";

export default function Passes() {
  const { t } = useTranslation();
  const { societyId, flatId } = useLocalSearchParams<{ societyId: string; flatId: string }>();
  const { me } = useProfiles();
  const society = me?.societies.find((s) => s.id === societyId);
  const base = `/api/societies/${societyId}/passes`;
  const passes = useGet<PassOut[]>(base);
  const [name, setName] = useState("");
  const [hours, setHours] = useState(24);
  const [entries, setEntries] = useState(1);
  const [id, setId] = useState(randomUUID);
  const shown = passes.data?.filter((p) => p.flat_id === flatId) ?? [];

  const share = (pass: PassOut) =>
    Share.share({
      message: t("pass.message", {
        society: society?.name ?? "",
        code: pass.code,
        time: formatTime(pass.valid_until),
      }),
    });

  const create = useSend(async () => {
    // Otherwise the keyboard comes back after sharing and hides the new pass.
    Keyboard.dismiss();
    const from = new Date();
    const pass = await api<PassOut>(base, {
      method: "POST",
      body: {
        id,
        flat_id: flatId,
        visitor_name: name.trim() || null,
        valid_from: from.toISOString(),
        valid_until: new Date(from.getTime() + hours * 3600_000).toISOString(),
        max_entries: entries,
      },
    });
    setId(randomUUID());
    setName("");
    await share(pass);
  });
  const cancel = useSend((passId: string) => api(`${base}/${passId}/cancel`, { method: "POST" }));
  const confirmCancel = (passId: string) =>
    Alert.alert(t("pass.cancel"), t("common.confirm"), [
      { text: t("common.no"), style: "cancel" },
      { text: t("common.yes"), style: "destructive", onPress: () => void cancel.mutateAsync(passId).catch(() => undefined) },
    ]);
  // The server sends the newest first. It stays in sight above the form.
  const newest = shown[0]?.status === "active" ? shown[0] : undefined;
  const card = (pass: PassOut) => (
    <Card key={pass.id}>
      <Row>
        <Title style={{ flex: 1 }}>{pass.code}</Title>
        <Chip label={t(`pass.${pass.status}`)} tone={pass.status === "active" ? "soft" : undefined} />
      </Row>
      {pass.visitor_name ? <Body>{pass.visitor_name}</Body> : null}
      <Muted>
        {t("pass.until", { time: formatTime(pass.valid_until) })} ·{" "}
        {t("pass.used", { used: pass.used_entries, max: pass.max_entries })}
      </Muted>
      {pass.status === "active" ? (
        <Row>
          <Button grow label={t("pass.share")} onPress={() => share(pass)} />
          <Button grow kind="secondary" label={t("pass.cancel")} onPress={() => confirmCancel(pass.id)} />
        </Row>
      ) : null}
    </Card>
  );

  return (
    <Screen>
      <Header title={t("home.passes")} />
      {newest ? card(newest) : null}
      <Card>
        <Title>{t("pass.new")}</Title>
        <Field label={t("pass.guestName")} value={name} onChangeText={setName} maxLength={120} />
        <Body>{t("pass.validFor")}</Body>
        <Choices
          options={[
            { value: 4, label: t("pass.hours4") },
            { value: 24, label: t("pass.day1") },
            { value: 72, label: t("pass.days3") },
            { value: 168, label: t("pass.days7") },
          ]}
          value={hours}
          onChange={setHours}
        />
        <Body>{t("pass.entries")}</Body>
        <Choices options={[1, 2, 5, 10].map((n) => ({ value: n, label: String(n) }))} value={entries} onChange={setEntries} />
        <Button label={t("pass.create")} onPress={() => create.mutateAsync().catch(() => undefined)} />
        <ErrorText error={create.error ?? cancel.error} />
      </Card>
      <Loadable query={passes} empty={!shown.length}>
        {shown.filter((p) => p !== newest).map(card)}
      </Loadable>
    </Screen>
  );
}
