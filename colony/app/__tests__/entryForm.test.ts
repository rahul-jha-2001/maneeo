import {
  entrySubmitState,
  filterFlats,
  isEntryDirty,
  knownVisitorUpdates,
} from "../src/gate/entryForm";
import { gateFlat } from "./support/gate";

describe("new entry form logic", () => {
  const flats = [
    gateFlat({ id: "f1", label: "A-101", resident_names: ["Ravi"], can_ask_in_app: true }),
    gateFlat({ id: "f2", label: "A-102", resident_names: ["Meera"], can_ask_in_app: false }),
    gateFlat({ id: "f3", label: "B-203", resident_names: ["Asha"], can_ask_in_app: true }),
  ];

  it("filters flats by block and search text", () => {
    expect(filterFlats(flats, "A", "").map((f) => f.id)).toEqual(["f1", "f2"]);
    expect(filterFlats(flats, "A", "102").map((f) => f.id)).toEqual(["f2"]);
    expect(filterFlats(flats, null, "asha").map((f) => f.id)).toEqual(["f3"]);
  });

  it("reports what is missing until type, flat, uploaded photo and internet are ready", () => {
    const base = {
      kind: "delivery" as const,
      flatIds: ["f1"],
      flats,
      photoUri: "file://p.jpg",
      photoStatus: "uploaded" as const,
      photoId: "photo-1",
      phone: "",
      online: true,
    };

    expect(entrySubmitState({ ...base, kind: null })).toMatchObject({ ready: false, reason: "kind" });
    expect(entrySubmitState({ ...base, flatIds: [] })).toMatchObject({ ready: false, reason: "flat" });
    expect(entrySubmitState({ ...base, photoUri: null })).toMatchObject({ ready: false, reason: "photo" });
    expect(entrySubmitState({ ...base, photoStatus: "uploading", photoId: null })).toMatchObject({
      ready: false,
      reason: "photo_uploading",
    });
    expect(entrySubmitState({ ...base, photoStatus: "error", photoId: null })).toMatchObject({
      ready: false,
      reason: "photo_failed",
    });
    expect(entrySubmitState({ ...base, phone: "123" })).toMatchObject({ ready: false, reason: "phone" });
    expect(entrySubmitState({ ...base, online: false })).toMatchObject({ ready: false, reason: "offline" });

    expect(entrySubmitState(base)).toMatchObject({ ready: true, reason: null, canAskInApp: true });
    expect(entrySubmitState({ ...base, flatIds: ["f2"] })).toMatchObject({
      ready: true,
      canAskInApp: false,
    });
    // Multi-flat delivery: if at least one flat can answer in app, canAskInApp is true.
    expect(entrySubmitState({ ...base, flatIds: ["f1", "f2"] })).toMatchObject({
      ready: true,
      canAskInApp: true,
    });
  });

  it("tracks dirty state when any field is filled", () => {
    const empty = {
      kind: null,
      flatIds: [],
      photoUri: null,
      phone: "",
      name: "",
      company: "",
      vehicle: "",
      party: 1,
    };
    expect(isEntryDirty(empty)).toBe(false);
    expect(isEntryDirty({ ...empty, kind: "guest" })).toBe(true);
    expect(isEntryDirty({ ...empty, party: 2 })).toBe(true);
  });

  it("fills known visitor values without overwriting anything already typed", () => {
    expect(
      knownVisitorUpdates({
        name: "Suresh",
        company: "",
        vehicle: "",
        known: { visitor_name: "Ravi", company: "Swiggy", vehicle_number: "KA01AB1234" },
      }),
    ).toEqual({
      name: "Suresh",
      company: "Swiggy",
      vehicle: "KA01AB1234",
    });
  });
});
