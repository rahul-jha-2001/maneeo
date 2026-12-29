import {
  countdownParts,
  formatCountdown,
  formatDurationParts,
  minutesInside,
  secondsLeft,
} from "../src/gate/countdown";
import { START } from "./support/gate";

const iso = (ms: number) => new Date(ms).toISOString();

describe("countdown", () => {
  it("counts to the server's time even when the phone clock is wrong", () => {
    const phoneNow = START - 3600_000; // one hour slow
    const offset = START - phoneNow;
    const expiresAt = iso(START + 24_000);
    expect(secondsLeft(expiresAt, offset, phoneNow)).toBe(24);
    expect(secondsLeft(expiresAt, offset, phoneNow + 30_000)).toBe(0);
  });

  it("has nothing to count when there is no expiry", () => {
    expect(secondsLeft(null, 0, START)).toBe(0);
  });

  it("reads as minutes and seconds", () => {
    expect(formatCountdown(24)).toBe("0:24");
    expect(formatCountdown(252)).toBe("4:12");
    expect(countdownParts(90)).toEqual({ minutes: 1, seconds: 30 });
  });

  it("calculates duration inside in minutes and hours", () => {
    const entered = iso(START);
    expect(minutesInside(entered, entered, 0, START + 12 * 60_000)).toBe(12);
    expect(formatDurationParts(12)).toEqual({ hours: 0, minutes: 12 });
    expect(formatDurationParts(75)).toEqual({ hours: 1, minutes: 15 });
  });
});
