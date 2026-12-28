import { useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { Alert } from "react-native";

import { ApiError } from "../../api/client";
import type { FlatDetail } from "../../api/types";
import { toIndianPhone } from "../../auth/AuthProvider";
import { useGet, useSend } from "../../features/api";
import { openPerson } from "../../features/PersonName";
import { Header } from "../../features/TopBar";
import { canAnywhere } from "../../home/access";
import { api, useProfiles } from "../../session";
import { Body, Button, Card, Chip, ErrorText, Field, Loadable, Muted, Row, Screen, Strong } from "../../ui";

const HOME = ["owner", "tenant", "family"];

export default function Family() {
  const { t } = useTranslation();
  const { societyId, flatId } = useLocalSearchParams<{ societyId: string; flatId: string }>();
  const { me } = useProfiles();
  const seesPeople = canAnywhere(me, societyId, "see_people");
  const mine = me?.societies.find((s) => s.id === societyId)?.flats.find((f) => f.id === flatId);
  const canAdd = mine !== undefined && mine.relation !== "family" && mine.lives_here;
  const flat = useGet<FlatDetail>(`/api/societies/${societyId}/flats/${flatId}`);
  const [name, setName] = useState("");
  const [phone, setPhone] = useState("");
  const base = `/api/societies/${societyId}/flat-users`;

  const add = useSend(async () => {
    const number = toIndianPhone(phone);
    if (!number) throw new ApiError(0, "invalid_phone", "");
    await api(base, {
      method: "POST",
      body: { flat_id: flatId, name: name.trim(), phone: number, relation: "family", sees_bills: false },
    });
    setName("");
    setPhone("");
  });
  const end = useSend((id: string) => api(`${base}/${id}/end`, { method: "POST", body: {} }));

  return (
    <Screen onRefresh={() => void flat.refetch()}>
      <Header title={t("home.family")} />
      <Loadable query={flat}>
        {/* Household help is listed under daily help. */}
        {flat.data?.people.filter((p) => HOME.includes(p.relation)).map((person) => (
          <Card
            key={person.id}
            onPress={() => openPerson(societyId, person.user_id)}
            footer={
              canAdd && person.relation === "family" && person.status === "active" ? (
                <Button
                  kind="secondary"
                  label={t("family.end")}
                  onPress={() =>
                    Alert.alert(t("family.end"), t("common.confirm"), [
                      { text: t("common.no"), style: "cancel" },
                      { text: t("common.yes"), onPress: () => end.mutate(person.id) },
                    ])
                  }
                />
              ) : null
            }
          >
            <Row>
              <Strong>{person.name}</Strong>
              <Chip label={t(`relation.${person.relation}`)} />
              {person.has_joined || !seesPeople ? null : <Chip tone="warn" label={t("person.notJoined")} />}
            </Row>
            {person.phone ? <Body>{person.phone}</Body> : null}
          </Card>
        ))}
      </Loadable>
      {flat.data?.parking.length ? (
        <Card>
          <Strong>{t("parking.title")}</Strong>
          {flat.data.parking.map((slot) => (
            <Body key={slot.id}>
              {slot.number} · {t(`parking.${slot.kind}`)}
            </Body>
          ))}
        </Card>
      ) : null}
      {canAdd ? (
        <Card>
          <Strong>{t("family.add")}</Strong>
          <Field label={t("family.name")} value={name} onChangeText={setName} maxLength={120} />
          <Field label={t("family.phone")} value={phone} onChangeText={setPhone} keyboardType="phone-pad" maxLength={15} />
          <Button label={t("common.add")} disabled={!name.trim() || !phone.trim()} onPress={() => add.mutateAsync().catch(() => undefined)} />
        </Card>
      ) : (
        <Muted>{t("family.only")}</Muted>
      )}
      <ErrorText error={add.error ?? end.error} />
    </Screen>
  );
}
