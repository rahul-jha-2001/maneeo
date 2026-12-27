import { formatMonth, rupees } from "../src/features/format";
import { parseLink } from "../src/push";

jest.mock("expo-notifications", () => ({}));
jest.mock("expo-crypto", () => ({}));
jest.mock("../src/storage", () => ({ storage: {} }));

it("writes money the Indian way, to the paisa", () => {
  expect([0, 5, 99900, 100000, 12345650, 1000000000].map(rupees)).toEqual([
    "₹0",
    "₹0.05",
    "₹999",
    "₹1,000",
    "₹1,23,456.50",
    "₹1,00,00,000",
  ]);
  expect(formatMonth("2027-01-01")).toBe("January 2027");
});

it("opens dues from an alert, and ignores alerts it does not know", () => {
  const link = { society_id: "s", id: "f" };
  expect(parseLink({ ...link, screen: "dues" })).toEqual({ screen: "dues", societyId: "s", id: "f" });
  expect(parseLink({ ...link, screen: "lottery" })).toBeNull();
  expect(parseLink({ screen: "dues", id: "f" })).toBeNull();
});
