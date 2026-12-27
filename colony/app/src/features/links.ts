import type { Href } from "expo-router";

import type { PushLink } from "../push";

const pathnames = {
  visit: "/visit/[id]",
  request: "/requests/[id]",
  notice: "/notices/[id]",
  chat: "/chat/[id]",
  dues: "/dues/[id]",
} as const;

/** The screen an alert opens. */
export const hrefFor = (link: PushLink): Href => ({
  pathname: pathnames[link.screen],
  params: { id: link.id, societyId: link.societyId },
});
