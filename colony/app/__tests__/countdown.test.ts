import { clockOffset, formatCountdown, secondsLeft } from "../src/gate/countdown";
import { START } from "./support/gate";

const iso = (ms: number) => new Date(ms).toISOString();

describe("countdown", () => {
  it("counts to the server's time even when the phone clock is wrong", () => {
    const phoneNow = START - 3600_000; // one hour slow
    const offset = clockOffset(iso(START), phoneNow);
    const answerBy = iso(START + 24_000);
    expect(secondsLeft(answerBy, offset, phoneNow)).toBe(24);
    expect(secondsLeft(answerBy, offset, phoneNow + 30_000)).toBe(0);
  });

  it("has nothing to count when the visit is no longer waiting", () => {
    expect(secondsLeft(null, 0, START)).toBe(0);
  });

  it("reads as minutes and seconds", () => {
    expect(formatCountdown(24)).toBe("0:24");
    expect(formatCountdown(90)).toBe("1:30");
  });
});
