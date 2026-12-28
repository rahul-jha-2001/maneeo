import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery } from "@tanstack/react-query";
import { useState } from "react";
import { useForm, useWatch } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { api, call } from "../api/client";
import { uploadPhotos } from "../api/files";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { ActionForm } from "../ui/ActionForm";
import { Confirm, Dialog, Loaded, LoadedPages, PageHead } from "../ui/components";
import { formatDateTime, withOffset } from "../ui/format";
import { Check, Field } from "../ui/form";
import { useAction, usePaged } from "../ui/hooks";
import { PersonLink } from "../ui/PersonLink";
import { required } from "../ui/schema";

type Notice = Schemas["NoticeOut"];

export function Notices() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const path = { society_id: society.id };
  const [adding, setAdding] = useState(false);
  const query = usePaged([society.id, "notices"], (before) =>
    call(api.GET("/api/societies/{society_id}/notices", { params: { path, query: { before } } })),
  );
  return (
    <>
      <PageHead title={t("nav.notices")}>
        <button type="button" className="primary" onClick={() => setAdding(true)}>
          {t("notices.new")}
        </button>
      </PageHead>
      {adding && <NewNotice onClose={() => setAdding(false)} />}
      <LoadedPages query={query} empty={t("notices.empty")}>
        {(items) => (
          <ul className="notices">
            {items.map((notice) => (
              <Item key={notice.id} notice={notice} societyId={society.id} />
            ))}
          </ul>
        )}
      </LoadedPages>
    </>
  );
}

function Item({ notice, societyId }: { notice: Notice; societyId: string }) {
  const { t } = useTranslation();
  const [open, setOpen] = useState<"readers" | "withdraw" | null>(null);
  const [now] = useState(() => Date.now());
  const path = { society_id: societyId, notice_id: notice.id };
  const withdraw = useAction(
    () =>
      call(api.POST("/api/societies/{society_id}/notices/{notice_id}/withdraw", { params: { path } })),
    () => setOpen(null),
    t("done.noticeWithdrawn"),
  );
  const ended = notice.expires_at ? Date.parse(notice.expires_at) <= now : false;
  return (
    <li className="ticket">
      <h2>{notice.title}</h2>
      <span className="chips">
        {notice.is_urgent && <span className="chip urgent">{t("notices.urgentChip")}</span>}
        {notice.withdrawn_at && <span className="chip late">{t("notices.withdrawn")}</span>}
        {!notice.withdrawn_at && ended && <span className="chip">{t("notices.expired")}</span>}
        <span className="chip">
          {notice.blocks.length
            ? t("notices.blocks", { names: notice.blocks.join(", ") })
            : t("notices.everyone")}
        </span>
      </span>
      <p className="description">{notice.body}</p>
      {notice.photos.length > 0 && (
        <div className="photos">
          {notice.photos.map((photo) => (
            <a key={photo.id} href={photo.url} target="_blank" rel="noreferrer">
              <img src={photo.url} alt={t("common.photo")} />
            </a>
          ))}
        </div>
      )}
      <span className="hint">
        {t("notices.by", { who: notice.posted_by, at: formatDateTime(notice.published_at) })}
      </span>
      {notice.expires_at && !ended && !notice.withdrawn_at && (
        <span className="hint">{t("notices.ends", { at: formatDateTime(notice.expires_at) })}</span>
      )}
      {notice.can_manage && (
        <div className="actions">
          <button type="button" onClick={() => setOpen("readers")}>
            {t("notices.readers")}
          </button>
          {!notice.withdrawn_at && (
            <button type="button" className="danger" onClick={() => setOpen("withdraw")}>
              {t("notices.withdraw")}
            </button>
          )}
        </div>
      )}
      {open === "readers" && (
        <Readers notice={notice} societyId={societyId} onClose={() => setOpen(null)} />
      )}
      {open === "withdraw" && (
        <Confirm
          title={t("notices.withdrawTitle")}
          body={t("notices.withdrawBody")}
          action={t("notices.withdraw")}
          busy={withdraw.isPending}
          error={withdraw.error}
          onConfirm={() => withdraw.mutate(undefined)}
          onClose={() => setOpen(null)}
        />
      )}
    </li>
  );
}

function Readers({
  notice,
  societyId,
  onClose,
}: {
  notice: Notice;
  societyId: string;
  onClose: () => void;
}) {
  const { t } = useTranslation();
  const query = useQuery({
    queryKey: [societyId, "notices", notice.id, "readers"],
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}/notices/{notice_id}/readers", {
          params: { path: { society_id: societyId, notice_id: notice.id } },
        }),
      ),
  });
  return (
    <Dialog title={t("notices.readers")} onClose={onClose}>
      <Loaded query={query}>
        {(data) => (
          <>
            <p>{t("notices.readCount", { read: data.read, total: data.total })}</p>
            {data.total > 0 && data.not_read.length === 0 && <p>{t("notices.allRead")}</p>}
            <ul>
              {data.not_read.map((person) => (
                <li key={`${person.user_id}-${person.flat}`}>
                  {person.flat}: <PersonLink id={person.user_id} name={person.name} />
                  {!person.has_joined && (
                    <>
                      {" "}
                      <span className="chip">{t("person.notJoined")}</span>
                    </>
                  )}
                </li>
              ))}
            </ul>
          </>
        )}
      </Loaded>
    </Dialog>
  );
}

const schema = z
  .object({
    title: required.max(200),
    body: required.max(4000),
    who: z.enum(["everyone", "blocks"]),
    block_ids: z.array(z.string()),
    urgent: z.boolean(),
    until: z.string(),
    photos: z.custom<FileList>().optional(),
  })
  .refine((v) => v.who === "everyone" || v.block_ids.length > 0, {
    path: ["block_ids"],
    message: "notices.pickBlock",
  });

function NewNotice({ onClose }: { onClose: () => void }) {
  const { t } = useTranslation();
  const { society, access } = useSociety();
  // One id for this form, so pressing post again after a lost reply posts it once.
  const [id] = useState(() => crypto.randomUUID());
  const path = { society_id: society.id };
  const blocks = useQuery({
    queryKey: [society.id, "blocks"],
    queryFn: () => call(api.GET("/api/societies/{society_id}/blocks", { params: { path } })),
  });
  const everywhere = access.can("notices");
  const allowed = blocks.data?.filter((b) => everywhere || access.blocksFor("notices").includes(b.id));
  const form = useForm<z.infer<typeof schema>>({
    resolver: zodResolver(schema),
    defaultValues: {
      title: "",
      body: "",
      who: everywhere ? "everyone" : "blocks",
      block_ids: [],
      urgent: false,
      until: "",
    },
  });
  const who = useWatch({ control: form.control, name: "who" });
  const errors = form.formState.errors;
  const save = useAction(
    async (values: z.infer<typeof schema>) =>
      call(
        api.POST("/api/societies/{society_id}/notices", {
          params: { path },
          body: {
            id,
            title: values.title,
            body: values.body,
            is_urgent: values.urgent,
            block_ids: values.who === "everyone" ? [] : values.block_ids,
            expires_at: values.until ? withOffset(values.until) : null,
            photo_ids: await uploadPhotos(society.id, values.photos, "notice"),
          },
        }),
      ),
    onClose,
    t("done.noticePosted"),
  );
  return (
    <Dialog title={t("notices.new")} onClose={onClose}>
      <ActionForm
        onSubmit={form.handleSubmit((values) => save.mutate(values))}
        action={save}
        submit={t("notices.post")}
      >
        <Field label={t("notices.title")} error={errors.title?.message}>
          <input {...form.register("title")} />
        </Field>
        <Field label={t("notices.body")} error={errors.body?.message}>
          <textarea rows={5} {...form.register("body")} />
        </Field>
        {everywhere && (blocks.data?.length ?? 0) > 0 && (
          <Field label={t("notices.who")}>
            <select {...form.register("who")}>
              <option value="everyone">{t("notices.everyone")}</option>
              <option value="blocks">{t("notices.someBlocks")}</option>
            </select>
          </Field>
        )}
        {who === "blocks" && (
          <fieldset>
            <legend>{t("common.block")}</legend>
            {allowed?.map((block) => (
              <Check
                key={block.id}
                label={block.name}
                value={block.id}
                {...form.register("block_ids")}
              />
            ))}
            {errors.block_ids && (
              <span className="field-error" role="alert">
                {t("notices.pickBlock")}
              </span>
            )}
          </fieldset>
        )}
        <Check label={t("notices.urgent")} {...form.register("urgent")} />
        <Field label={t("notices.until")} hint={t("notices.untilHint")}>
          <input type="datetime-local" {...form.register("until")} />
        </Field>
        <Field label={t("common.addPhotos")}>
          <input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            multiple
            {...form.register("photos")}
          />
        </Field>
      </ActionForm>
    </Dialog>
  );
}
