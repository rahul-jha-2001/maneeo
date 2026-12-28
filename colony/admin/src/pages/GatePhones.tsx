import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import QRCode from "qrcode";
import { useEffect, useState } from "react";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { ActionsHeading, Confirm, Dialog, Empty, Loaded, PageHead, Table } from "../ui/components";
import { formatDateTime, formatTime } from "../ui/format";
import { Field } from "../ui/form";
import { useAction } from "../ui/hooks";
import { required } from "../ui/schema";

type Device = Schemas["GateDeviceOut"];
type Open = { kind: "gate" | "device" } | { kind: "revoke"; device: Device } | null;

export function GatePhones() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const societyId = society.id;
  const path = { society_id: societyId };
  const [open, setOpen] = useState<Open>(null);
  const close = () => setOpen(null);
  const gates = useQuery({
    queryKey: [societyId, "gates"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/gates", { params: { path } })),
  });
  const devices = useQuery({
    queryKey: [societyId, "devices"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/gate-devices", { params: { path } })),
    refetchInterval: 10_000,
  });
  const gateName = (id: string) => gates.data?.find((g) => g.id === id)?.name;

  return (
    <>
      <PageHead title={t("nav.gate-phones")}>
        <button type="button" onClick={() => setOpen({ kind: "gate" })}>
          {t("devices.addGate")}
        </button>
        <button
          type="button"
          className="primary"
          disabled={!gates.data?.length}
          onClick={() => setOpen({ kind: "device" })}
        >
          {t("devices.add")}
        </button>
      </PageHead>
      <Loaded query={devices}>
        {(list) =>
          list.length === 0 ? (
            <Empty>{t("devices.empty")}</Empty>
          ) : (
            <Table>
              <thead>
                <tr role="row">
                  <th role="columnheader">{t("common.name")}</th>
                  <th role="columnheader">{t("gate.gate")}</th>
                  <th role="columnheader">{t("common.status")}</th>
                  <ActionsHeading />
                </tr>
              </thead>
              <tbody>
                {list.map((device) => (
                  <tr role="row" key={device.id}>
                    <td role="cell" data-label={t("common.name")}>{device.label}</td>
                    <td role="cell" data-label={t("gate.gate")}>{gateName(device.gate_id)}</td>
                    <td role="cell" data-label={t("common.status")}>
                      {t(`devices.state.${device.state}`)}
                      <span className="sub">
                        {device.last_seen_at
                          ? t("devices.lastSeen", { at: formatDateTime(device.last_seen_at) })
                          : t("devices.never")}
                      </span>
                    </td>
                    <td role="cell" className="actions">
                      {device.state !== "revoked" && (
                        <button
                          type="button"
                          aria-label={`${t("devices.revoke")}: ${device.label}`}
                          onClick={() => setOpen({ kind: "revoke", device })}
                        >
                          {t("devices.revoke")}
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </Table>
          )
        }
      </Loaded>
      <section className="panel">
        <h2>{t("devices.gates")}</h2>
        <Loaded query={gates}>
          {(list) => (
            <ul>
              {list.map((gate) => (
                <li key={gate.id}>
                  {gate.name}
                  {!gate.is_active && ` (${t("common.inactive")})`}
                </li>
              ))}
            </ul>
          )}
        </Loaded>
      </section>
      {open?.kind === "gate" && (
        <Dialog title={t("devices.addGate")} onClose={close}>
          <AddGate societyId={societyId} done={close} />
        </Dialog>
      )}
      {open?.kind === "device" && (
        <Dialog title={t("devices.add")} onClose={close}>
          <AddDevice societyId={societyId} gates={gates.data?.filter((g) => g.is_active) ?? []} />
        </Dialog>
      )}
      {open?.kind === "revoke" && (
        <Revoke societyId={societyId} device={open.device} onClose={close} />
      )}
    </>
  );
}

const gateSchema = z.object({ name: required.max(120) });

function AddGate({ societyId, done }: { societyId: string; done: () => void }) {
  const { t } = useTranslation();
  const form = useForm({ resolver: zodResolver(gateSchema), defaultValues: { name: "" } });
  const add = useAction(
    (body: z.infer<typeof gateSchema>) =>
      call(
        api.POST("/api/societies/{society_id}/gates", {
          params: { path: { society_id: societyId } },
          body,
        }),
      ),
    done,
    t("done.gateAdded"),
  );
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("common.add")}>
      <Field label={t("common.name")} error={form.formState.errors.name?.message}>
        <input {...form.register("name")} />
      </Field>
    </ActionForm>
  );
}

const deviceSchema = z.object({ gate_id: required, label: required.max(120) });

function AddDevice({ societyId, gates }: { societyId: string; gates: Schemas["GateOut"][] }) {
  const { t } = useTranslation();
  const form = useForm({
    resolver: zodResolver(deviceSchema),
    defaultValues: { gate_id: gates[0]?.id ?? "", label: "" },
  });
  const add = useAction((body: z.infer<typeof deviceSchema>) =>
    call(
      api.POST("/api/societies/{society_id}/gate-devices", {
        params: { path: { society_id: societyId } },
        body,
      }),
    ),
  );
  if (add.data) return <EnrolCode code={add.data.enrol_code} until={add.data.enrol_expires_at} />;
  const errors = form.formState.errors;
  return (
    <ActionForm onSubmit={form.handleSubmit((v) => add.mutate(v))} action={add} submit={t("devices.add")}>
      <Field label={t("gate.gate")} error={errors.gate_id?.message}>
        <select {...form.register("gate_id")}>
          {gates.map((gate) => (
            <option key={gate.id} value={gate.id}>
              {gate.name}
            </option>
          ))}
        </select>
      </Field>
      <Field label={t("devices.label")} error={errors.label?.message}>
        <input {...form.register("label")} />
      </Field>
    </ActionForm>
  );
}

/** The QR holds the bare one-time code, drawn here so it never leaves the browser. */
function EnrolCode({ code, until }: { code: string; until: string }) {
  const { t } = useTranslation();
  const [image, setImage] = useState("");
  useEffect(() => {
    void QRCode.toDataURL(code, { width: 280, margin: 2 }).then(setImage);
  }, [code]);
  return (
    <div className="enrol">
      <p>{t("devices.scan", { at: formatTime(until) })}</p>
      {image && <img src={image} width={280} height={280} alt={t("devices.qr")} />}
    </div>
  );
}

function Revoke({
  societyId,
  device,
  onClose,
}: {
  societyId: string;
  device: Device;
  onClose: () => void;
}) {
  const { t } = useTranslation();
  const revoke = useAction(
    () =>
      call(
        api.POST("/api/societies/{society_id}/gate-devices/{device_id}/revoke", {
          params: { path: { society_id: societyId, device_id: device.id } },
        }),
      ),
    onClose,
    t("done.phoneRemoved"),
  );
  return (
    <Confirm
      title={t("devices.revoke")}
      body={t("devices.revokeBody", { name: device.label })}
      action={t("devices.revoke")}
      busy={revoke.isPending}
      error={revoke.error}
      onConfirm={() => revoke.mutate(undefined)}
      onClose={onClose}
    />
  );
}
