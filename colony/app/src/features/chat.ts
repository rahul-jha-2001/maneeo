import type { TFunction } from "i18next";

import type { ChannelOut, PhotoLink } from "../api/types";

export function channelName(t: TFunction, channel: Pick<ChannelOut, "kind" | "block">): string {
  return channel.kind === "block"
    ? t("chat.block", { name: channel.block ?? "" })
    : t(`chat.${channel.kind}`);
}

const seen = new Map<string, { url: string; at: number }>();
const KEEP_MS = 8 * 60_000; // links work for ten minutes

/** Every refresh brings a new link to the same photo. Keep the first, or photos flicker. */
export function steadyUrl(photo: PhotoLink, now = Date.now()): string {
  const known = seen.get(photo.id);
  if (known && now - known.at < KEEP_MS) return known.url;
  seen.set(photo.id, { url: photo.url, at: now });
  return photo.url;
}
