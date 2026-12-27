import { dayFromNow } from "../src/features/format";

test("days ahead use the phone's calendar and roll over month and year", () => {
  const lateEvening = new Date(2026, 11, 30, 23, 45);
  expect(dayFromNow(0, lateEvening)).toBe("2026-12-30");
  expect(dayFromNow(1, lateEvening)).toBe("2026-12-31");
  expect(dayFromNow(3, lateEvening)).toBe("2027-01-02");
});
