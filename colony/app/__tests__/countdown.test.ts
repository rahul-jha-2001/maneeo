import { clockOffset, formatCountdown, secondsLeft } from "../src/gate/countdown";
import { START } from "./support/gate";

const iso = (ms: number) => new Date(ms).toISOString();

describe("countdown", () => {
  it("counts to the server's time even when the phone clock is wrong", () => {
    const phoneNow = START - 3600_000; // one hour slow
    const offset = clockOffset(iso(START), phoneNow);
    const visit = { answerBy: iso(START + 24_000), arrivedAt: iso(phoneNow) };
    expect(secondsLeft(visit, 60, offset, phoneNow)).toBe(24);
    expect(secondsLeft(visit, 60, offset, phoneNow + 30_000)).toBe(0);
  });

  it("uses the society's seconds for an entry the server has not seen", () => {
    const visit = { answerBy: null, arrivedAt: iso(START) };
    expect(secondsLeft(visit, 90, 5000, START + 1000)).toBe(89);
    expect(secondsLeft(visit, 90, 0, START - 10_000)).toBe(90);
  });

  it("reads as minutes and seconds", () => {
    expect(formatCountdown(24)).toBe("0:24");
    expect(formatCountdown(90)).toBe("1:30");
  });
});
