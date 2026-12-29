import type { Me } from "../api/types";

export type Permission =
  | "settings"
  | "admins"
  | "staff"
  | "people"
  | "see_people"
  | "requests"
  | "see_requests"
  | "gate"
  | "gate_entry"
  | "notices"
  | "money";

/** Holds the permission in any block, for what is shown about people rather than done to one. */
export function canAnywhere(me: Me | undefined, societyId: string, permission: Permission): boolean {
  const roles = me?.societies.find((s) => s.id === societyId)?.roles ?? [];
  return roles.some((r) => r.permissions.includes(permission));
}

/** A role that belongs to a block gives its permissions in that block only. */
export function can(me: Me | undefined, societyId: string, permission: Permission, blockId?: string | null): boolean {
  const roles = me?.societies.find((s) => s.id === societyId)?.roles ?? [];
  return roles.some((r) => (!r.block_id || r.block_id === blockId) && r.permissions.includes(permission));
}
