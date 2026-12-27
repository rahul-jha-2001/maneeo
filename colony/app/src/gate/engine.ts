import { ApiError, NetworkError, type Api } from "../api/client";
import type { CallNumber, GateData, ShiftIn, ShiftOut, SyncOut, VisitOut } from "../api/types";
import { findCode, type CodeMatch } from "./codes";
import { clockOffset } from "./countdown";
import { fromServer, shiftList, type LocalVisit } from "./visitState";
import type { EventDraft, GateStore, QueueItem, Shift, Snapshot } from "./store";

export type GateState = Snapshot & {
  online: boolean;
  /** The office switched this phone off. Nothing can be sent until it is scanned again. */
  revoked: boolean;
  offsetMs: number;
};

type Deps = {
  store: GateStore;
  api: Api;
  newId: () => string;
  now?: () => number;
  /** Builds the multipart body for a saved photo. */
  photoForm: (uri: string) => FormData;
  /** Removes a photo from the phone once the server has it. */
  deletePhoto?: (uri: string) => void;
};

const DATA_MAX_AGE = 10 * 60_000;

const isRevoked = (e: unknown) => e instanceof ApiError && e.code === "gate_phone_not_registered";

/** The server looked at it and said no; sending the same thing again cannot help. */
const isRefusal = (e: unknown): e is ApiError =>
  e instanceof ApiError &&
  e.status >= 400 &&
  e.status < 500 &&
  ![401, 408, 429].includes(e.status);

export function createGateEngine({ store, api, newId, now = Date.now, photoForm, deletePhoto }: Deps) {
  let state: GateState = {
    data: null,
    shift: null,
    visits: [],
    unsent: 0,
    rejected: [],
    online: true,
    revoked: false,
    offsetMs: 0,
  };
  const listeners = new Set<() => void>();
  let dataAt = 0;
  let running: Promise<void> | null = null;
  let again = false;

  const emit = (patch: Partial<GateState>) => {
    state = { ...state, ...patch };
    listeners.forEach((l) => l());
  };
  const reload = async () => emit(await store.snapshot());

  const call = async <T>(path: string, request?: Parameters<Api>[1]): Promise<T> => {
    try {
      const result = await api<T>(path, request);
      emit({ online: true, revoked: false });
      return result;
    } catch (error) {
      if (isRevoked(error)) emit({ revoked: true });
      else if (error instanceof NetworkError || (error as ApiError).status >= 500)
        emit({ online: false });
      throw error;
    }
  };

  async function sendShiftStep(item: QueueItem & { type: "shift_start" | "shift_end" }) {
    try {
      if (item.type === "shift_start")
        await call("/api/gate/shifts", { method: "POST", body: item.payload });
      else
        await call(`/api/gate/shifts/${item.payload.id}/end`, {
          method: "POST",
          body: { ended_at: item.payload.ended_at },
        });
      await store.done(item);
    } catch (error) {
      if (!isRefusal(error) || isRevoked(error)) throw error;
      await store.reject(item, error.code);
    }
  }

  async function sendEvents(batch: QueueItem[]): Promise<number> {
    const events = batch.flatMap((i) => (i.type === "event" ? [i.payload] : []));
    try {
      const out = await call<SyncOut>("/api/gate/sync", { method: "POST", body: { events } });
      return await store.settle(batch, out.results);
    } catch (error) {
      if (!isRefusal(error) || ![400, 413, 422].includes(error.status)) throw error;
      // One bad entry must not hold back the night: find it by sending them one by one.
      if (batch.length > 1) return sendEvents(batch.slice(0, 1));
      await store.reject(batch[0]!, error.code);
      return 1;
    }
  }

  async function flush() {
    for (;;) {
      await store.markStaleOffline(now());
      const batch = await store.nextBatch();
      const head = batch[0];
      if (!head) break;
      if (head.type === "event") {
        if ((await sendEvents(batch)) === 0) break;
      } else await sendShiftStep(head);
      await reload();
    }
    for (const photo of await store.photosToSend()) {
      try {
        await call(`/api/gate/visits/${photo.visit_id}/photo`, {
          method: "POST",
          form: photoForm(photo.uri),
        });
        await store.photoSent(photo.visit_id);
        deletePhoto?.(photo.uri);
      } catch (error) {
        if (!isRefusal(error) || isRevoked(error)) throw error;
        await store.photoRejected(photo, error.code, new Date(now()).toISOString());
      }
    }
  }

  async function refreshData() {
    const data = await call<GateData>("/api/gate/data");
    await store.saveData(data);
    dataAt = now();
    emit({ offsetMs: clockOffset(data.server_time, now()) });
  }

  /** False when the connection failed. */
  async function run(): Promise<boolean> {
    let connected = true;
    const steps = [
      // Data first when we have none: it carries the number to continue from.
      async () => {
        if (!state.data) await refreshData();
      },
      flush,
      async () => {
        if (now() - dataAt > DATA_MAX_AGE) await refreshData();
        await store.mergeVisits(await call<VisitOut[]>("/api/gate/visits"));
      },
    ];
    for (const step of steps) {
      try {
        await step();
      } catch (error) {
        // Everything unsent stays queued; the next round tries again. ``call`` set the flags.
        // With no connection the later steps would only wait for the same timeout.
        if (error instanceof NetworkError) {
          connected = false;
          break;
        }
      }
      await reload();
    }
    await reload();
    return connected;
  }

  /**
   * One round of upload and download. Never two at once: a call during a round asks for one
   * more, so whatever was saved meanwhile has been tried when the promise resolves.
   */
  function sync(): Promise<void> {
    if (running) {
      again = true;
      return running;
    }
    running = (async () => {
      let connected;
      do {
        again = false;
        connected = await run();
      } while (again && connected);
    })().finally(() => {
      running = null;
    });
    return running;
  }

  async function record(drafts: EventDraft[], photoUri?: string) {
    await store.record(drafts, new Date(now()).toISOString(), photoUri);
    await reload();
    void sync();
  }

  return {
    getState: () => state,
    subscribe(listener: () => void) {
      listeners.add(listener);
      return () => {
        listeners.delete(listener);
      };
    },
    load: reload,
    sync,
    refreshData: async () => {
      await refreshData();
      await reload();
    },
    record,

    /**
     * With the server: it checks the PIN. Without it the shift starts "PIN not checked".
     * The PIN is never stored. Throws ApiError for a wrong or locked PIN.
     */
    async startShift(membershipId: string, guardName: string, pin: string): Promise<Shift> {
      await sync();
      const body: ShiftIn = {
        id: newId(),
        membership_id: membershipId,
        pin,
        started_at: new Date(now()).toISOString(),
      };
      const shift: Shift = {
        id: body.id,
        membershipId,
        guardName,
        startedAt: body.started_at,
        pinVerified: false,
      };
      let upload: ShiftIn | null = { ...body, pin: null };
      // Older shift steps still waiting must reach the server before a new shift does.
      if ((await store.snapshot()).unsent === 0) {
        try {
          const saved = await call<ShiftOut>("/api/gate/shifts", { method: "POST", body });
          shift.pinVerified = saved.pin_verified;
          upload = null;
        } catch (error) {
          if (isRevoked(error) || (error instanceof ApiError && error.status < 500)) throw error;
        }
      }
      await store.startShift(shift, upload);
      await reload();
      void sync();
      return shift;
    },

    async endShift() {
      await store.endShift(new Date(now()).toISOString());
      await reload();
      void sync();
    },

    /** Looks the code up on the phone, and asks the server again if it is not there. */
    async findCode(code: string): Promise<CodeMatch | null> {
      const look = () =>
        state.data ? findCode(state.data, code, now() + state.offsetMs) : null;
      const found = look();
      if (found) return found;
      try {
        await refreshData();
      } catch {
        return null;
      }
      await reload();
      return look();
    },

    /** Everything this shift recorded. Without a connection, what is still on the phone. */
    async shiftVisits(shift: Shift): Promise<LocalVisit[]> {
      const saved = await call<VisitOut[]>(`/api/gate/shifts/${shift.id}/visits`).catch(() => []);
      return shiftList(saved.map(fromServer), state.visits, shift.startedAt);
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
