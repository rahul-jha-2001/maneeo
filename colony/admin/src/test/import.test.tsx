import { screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";

import type { Schemas } from "../api/types";
import { openAt } from "./render";
import { base, S, serve, SOCIETY } from "./server";

const clean: Schemas["ImportPreview"] = {
  rows: [{ row: 2, block: "A", flat: "101", owner_name: "Ravi", owner_phone: "+919000000001" }],
  problems: [],
  new_blocks: 1,
  new_flats: 1,
  new_people: 1,
};

async function upload(preview: Schemas["ImportPreview"]) {
  const sent = serve({
    ...base(["manager"]),
    [`POST ${S}/imports/preview`]: preview,
    [`POST ${S}/imports/confirm`]: { blocks_created: 1, flats_created: 1, people_invited: 1 },
  });
  const user = userEvent.setup();
  openAt(`/p/${SOCIETY}/import`);
  await user.upload(await screen.findByLabelText(/Excel file/), new File(["x"], "flats.xlsx"));
  await user.click(screen.getByRole("button", { name: "Check the sheet" }));
  return { sent, user };
}

const confirms = (sent: { path: string }[]) => sent.filter((s) => s.path.endsWith("/confirm"));

describe("import review", () => {
  it("lists every problem and will not import", async () => {
    const { sent } = await upload({
      ...clean,
      problems: [
        { row: 3, column: "Owner phone", message: "Not a phone number" },
        { row: 5, column: "Flat", message: "This flat is in the sheet twice" },
      ],
    });
    expect(await screen.findByText("Not a phone number")).toBeVisible();
    expect(screen.getByText("This flat is in the sheet twice")).toBeVisible();
    expect(screen.getByRole("button", { name: "Confirm import" })).toBeDisabled();
    expect(confirms(sent)).toHaveLength(0);
  });

  it("saves only after the office confirms", async () => {
    const { sent, user } = await upload(clean);
    const confirm = await screen.findByRole("button", { name: "Confirm import" });
    expect(screen.getByText(/New flats: 1/)).toBeVisible();
    expect(confirms(sent)).toHaveLength(0);
    await user.click(confirm);
    expect(await screen.findByText(/Imported. Blocks added: 1/)).toBeVisible();
    expect(confirms(sent)).toHaveLength(1);
  });
});
