import { ApiError, NetworkError, type Api } from "../api/client";
import type { CallNumber, GateData, GateEventIn, ShiftIn, SyncOut, VisitOut } from "../api/types";
import { findCode, type CodeMatch } from "./codes";
import { clockOffset } from "./countdown";
import { fromServer, type LocalVisit } from "./visitState";

export type Shift = { id: string; guardName: string; startedAt: string };

/** What must survive the app being closed. Entries are not here: only the server keeps those. */
export type Saved = { shift: Shift | null; photos: { visitId: string; uri: string }[] };

export type GateState = {
  data: GateData | null;
  shift: Shift | null;
  visits: LocalVisit[];
  online: boolean;
  /** The office switched this phone off. Nothing can be saved until it is scanned again. */
  revoked: boolean;
  offsetMs: number;
};

/** A step without the fields the engine fills in itself. */
export type EventDraft = Omit<GateEventIn, "id" | "shift_id">;

type Deps = {
  saved: { load: () => Promise<Saved | null>; save: (saved: Saved) => Promise<void> };
  api: Api;
  newId: () => string;
  now?: () => number;
  /** Builds the multipart body for a photo. */
  photoForm: (uri: string) => FormData;
  /** Removes a photo from the phone once the server has it. */
  deletePhoto?: (uri: string) => void;
};

const DATA_MAX_AGE = 10 * 60_000;
const EMPTY: GateState = {
  data: null,
  shift: null,
  visits: [],
  online: true,
  revoked: false,
  offsetMs: 0,
};

const isRevoked = (e: unknown) => e instanceof ApiError && e.code === "gate_phone_not_registered";

/** The server looked at it and said no; sending the same thing again cannot help. */
const isRefusal = (e: unknown): e is ApiError =>
  e instanceof ApiError && e.status >= 400 && e.status < 500 && ![401, 408, 429].includes(e.status);

/** The gate works only with internet: a step has happened when the server has saved it. */
export function createGateEngine({ saved, api, newId, now = Date.now, photoForm, deletePhoto }: Deps) {
  let state = EMPTY;
  let photos: Saved["photos"] = [];
  let dataAt = 0;
  let running: Promise<void> | null = null;
  // A list asked for before the last change must not put the old state back on screen.
  let changes = 0;
  // A step whose answer got lost keeps its id, so trying again cannot save it twice.
  const ids = new Map<string, string>();
  const listeners = new Set<() => void>();

  const emit = (patch: Partial<GateState>) => {
    state = { ...state, ...patch };
    listeners.forEach((l) => l());
  };
  const keep = () => saved.save({ shift: state.shift, photos });

  const call = async <T>(path: string, request?: Parameters<Api>[1]): Promise<T> => {
    try {
      const result = await api<T>(path, request);
      if (!state.online || state.revoked) emit({ online: true, revoked: false });
      return result;
    } catch (error) {
      if (isRevoked(error)) emit({ revoked: true, online: true });
      else if (error instanceof NetworkError || (error as ApiError).status >= 500) emit({ online: false });
      throw error;
    }
  };

  async function refreshData() {
    const data = await call<GateData>("/api/gate/data");
    dataAt = now();
    emit({ data, offsetMs: clockOffset(data.server_time, now()) });
  }

  async function refreshVisits() {
    const before = changes;
    const visits = await call<VisitOut[]>("/api/gate/visits");
    if (before === changes) emit({ visits: visits.map(fromServer) });
  }

  /** The entry is saved by now; its photo may need another try. */
  async function sendPhotos() {
    for (const photo of [...photos]) {
      try {
        await call(`/api/gate/visits/${photo.visitId}/photo`, { method: "POST", form: photoForm(photo.uri) });
      } catch (error) {
        if (!isRefusal(error) || isRevoked(error)) throw error;
      }
      photos = photos.filter((p) => p !== photo);
      await keep();
      deletePhoto?.(photo.uri);
    }
  }

  /** One round of reading. Never two at once. */
  function sync(): Promise<void> {
    running ??= (async () => {
      try {
        if (!state.data || now() - dataAt > DATA_MAX_AGE) await refreshData();
        await refreshVisits();
        await sendPhotos();
      } catch {
        // ``call`` has set the flags that the screen shows; the next round tries again.
      }
    })().finally(() => {
      running = null;
    });
    return running;
  }

  /**
   * Resolves only when the server has saved every step. Throws NetworkError when it could not be
   * reached, and ApiError with the server's reason when it said no.
   */
  async function record(drafts: EventDraft[], photoUri?: string) {
    const { shift } = state;
    if (!shift) throw new ApiError(0, "no_open_shift", "");
    const keyOf = (d: EventDraft) => [d.visit_id, d.kind, d.flat_id].join(" ");
    const events: GateEventIn[] = drafts.map((draft) => {
      const key = keyOf(draft);
      if (!ids.has(key)) ids.set(key, newId());
      return { ...draft, id: ids.get(key)!, shift_id: shift.id };
    });
    const { results } = await call<SyncOut>("/api/gate/sync", { method: "POST", body: { events } });
    drafts.forEach((draft) => ids.delete(keyOf(draft)));
    changes += 1;
    if (photoUri && results[0]?.status !== "rejected") {
      photos = [...photos, { visitId: drafts[0]!.visit_id, uri: photoUri }];
      await keep();
    }
    await refreshVisits().catch(() => undefined);
    void sync();
    const refused = results.find((r) => r.status === "rejected");
    if (refused) throw new ApiError(409, refused.code ?? "unknown", "");
  }

  return {
    getState: () => state,
    subscribe(listener: () => void) {
      listeners.add(listener);
      return () => {
        listeners.delete(listener);
      };
    },
    async load() {
      const found = await saved.load();
      photos = found?.photos ?? [];
      emit({ shift: found?.shift ?? null });
    },
    /** For a phone that was set up again: the old shift means nothing to its new record. */
    async reset() {
      photos = [];
      changes += 1;
      emit(EMPTY);
      await keep();
    },
    sync,
    record,

    /** The server checks the PIN, which is never stored. Throws for a wrong or locked PIN. */
    async startShift(roleId: string, guardName: string, pin: string): Promise<void> {
      const body: ShiftIn = { id: newId(), role_id: roleId, pin };
      const { started_at } = await call<{ started_at: string }>("/api/gate/shifts", { method: "POST", body });
      emit({ shift: { id: body.id, guardName, startedAt: started_at } });
      await keep();
    },

    async endShift() {
      if (!state.shift) return;
      try {
        await call(`/api/gate/shifts/${state.shift.id}/end`, { method: "POST" });
      } catch (error) {
        // A shift the server does not know is over as well.
        if (!(error instanceof ApiError && error.status === 404)) throw error;
      }
      emit({ shift: null });
      await keep();
    },

    /** Looks the code up on the phone, and asks the server again if it is not there. */
    async findCode(code: string): Promise<CodeMatch | null> {
      const look = () => (state.data ? findCode(state.data, code, now() + state.offsetMs) : null);
      const found = look();
      if (found) return found;
      await refreshData();
      return look();
    },

    /** Everything this shift recorded, newest first. */
    async shiftVisits(shift: Shift): Promise<LocalVisit[]> {
      return (await call<VisitOut[]>(`/api/gate/shifts/${shift.id}/visits`)).map(fromServer);
    },

    callNumber(visitId: string, flatId: string): Promise<CallNumber> {
      return call<CallNumber>("/api/gate/call-number", {
        method: "POST",
        body: { shift_id: state.shift?.id, visit_id: visitId, flat_id: flatId },
      });
    },
  };
}

export type GateEngine = ReturnType<typeof createGateEngine>;
