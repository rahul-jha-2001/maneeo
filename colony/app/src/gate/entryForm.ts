import type { GateFlat, KnownVisitorOut, VisitKind } from "../api/types";
import { toIndianPhone } from "../auth/AuthProvider";

export type EntryKind = Exclude<VisitKind, "daily_help">;

export const ENTRY_KINDS: EntryKind[] = ["delivery", "guest", "cab", "service"];

export const DELIVERY_COMPANIES = [
  "Swiggy",
  "Zomato",
  "Blinkit",
  "Zepto",
  "Amazon",
  "Flipkart",
] as const;

export const CAB_COMPANIES = ["Uber", "Ola", "Rapido"] as const;

export type PhotoUploadStatus = "idle" | "uploading" | "uploaded" | "error";

const plain = (s: string) => s.toLowerCase().replace(/[^\p{L}\p{M}\p{N}]/gu, "");

export function filterFlats(
  flats: GateFlat[],
  blockName: string | null,
  query: string,
): GateFlat[] {
  const byBlock = blockName
    ? flats.filter((f) => f.label.startsWith(`${blockName}-`))
    : flats;
  const wanted = plain(query);
  if (!wanted) return byBlock;
  return byBlock.filter(
    (f) =>
      plain(f.label).includes(wanted) ||
      f.resident_names.some((name) => plain(name).includes(wanted)),
  );
}

export type SubmitReason =
  | "kind"
  | "flat"
  | "photo"
  | "photo_uploading"
  | "photo_failed"
  | "phone"
  | "offline"
  | null;

export type EntrySubmitState = {
  ready: boolean;
  reason: SubmitReason;
  canAskInApp: boolean;
  chosenFlats: GateFlat[];
};

export function entrySubmitState({
  kind,
  flatIds,
  flats,
  photoUri,
  photoStatus,
  photoId,
  phone,
  online,
}: {
  kind: EntryKind | null;
  flatIds: string[];
  flats: GateFlat[];
  photoUri: string | null;
  photoStatus: PhotoUploadStatus;
  photoId: string | null;
  phone: string;
  online: boolean;
}): EntrySubmitState {
  const chosenFlats = flats.filter((f) => flatIds.includes(f.id));
  const canAskInApp = chosenFlats.some((f) => f.can_ask_in_app);
  let reason: SubmitReason = null;
  if (!online) reason = "offline";
  else if (!kind) reason = "kind";
  else if (chosenFlats.length === 0) reason = "flat";
  else if (!photoUri) reason = "photo";
  else if (photoStatus === "uploading") reason = "photo_uploading";
  else if (photoStatus === "error" || !photoId) reason = "photo_failed";
  else if (phone.trim() && !toIndianPhone(phone)) reason = "phone";

  return {
    ready: reason === null,
    reason,
    canAskInApp,
    chosenFlats,
  };
}

export function isEntryDirty({
  kind,
  flatIds,
  photoUri,
  phone,
  name,
  company,
  vehicle,
  party,
}: {
  kind: EntryKind | null;
  flatIds: string[];
  photoUri: string | null;
  phone: string;
  name: string;
  company: string;
  vehicle: string;
  party: number;
}): boolean {
  return Boolean(
    kind ||
      flatIds.length > 0 ||
      photoUri ||
      phone.trim() ||
      name.trim() ||
      company.trim() ||
      vehicle.trim() ||
      party > 1,
  );
}

/** Applies a known visitor suggestion without ever overwriting what the guard already typed. */
export function knownVisitorUpdates({
  name,
  company,
  vehicle,
  known,
}: {
  name: string;
  company: string;
  vehicle: string;
  known: KnownVisitorOut;
}): { name: string; company: string; vehicle: string } {
  return {
    name: name.trim() ? name : (known.visitor_name ?? ""),
    company: company.trim() ? company : (known.company ?? ""),
    vehicle: vehicle.trim() ? vehicle : (known.vehicle_number ?? ""),
  };
}
