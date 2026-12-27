import { en } from "../src/i18n/en";
import { hi } from "../src/i18n/hi";

const keys = (o: object, at = ""): string[] =>
  Object.entries(o).flatMap(([k, v]) => (typeof v === "string" ? [`${at}${k}`] : keys(v, `${at}${k}.`)));

it("has the same words in English and Hindi", () => {
  expect(keys(hi).sort()).toEqual(keys(en).sort());
});
