import { steadyUrl } from "../src/features/chat";

it("keeps one link per photo until it is about to stop working", () => {
  const link = (url: string) => ({ id: "p1", url });
  expect(steadyUrl(link("first"), 0)).toBe("first");
  expect(steadyUrl(link("second"), 5 * 60_000)).toBe("first");
  expect(steadyUrl(link("third"), 9 * 60_000)).toBe("third");
});
