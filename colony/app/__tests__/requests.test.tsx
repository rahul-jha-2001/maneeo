import { createElement } from "react";

import type { RequestDetail } from "../src/api/types";
import NewRequest from "../src/app/(app)/requests/new";
import RequestScreen from "../src/app/(app)/requests/[id]";
import { PhotoPicker } from "../src/features/PhotoPicker";
import { OfficeHome, SecretaryHome, WorkerHome } from "../src/features/StaffHome";
import "../src/i18n";
import { render } from "./support/render";

let mockRequest: RequestDetail;
const mockApi = jest.fn(async (path: string, options?: unknown) => ({}));
const mockLists: Record<string, unknown>[] = [];

jest.mock("expo-router", () => ({
  router: { push: jest.fn(), replace: jest.fn(), back: jest.fn(), canGoBack: () => true },
  useLocalSearchParams: () => ({ id: "q1", societyId: "s1" }),
  usePathname: () => "/",
}));
jest.mock("expo-crypto", () => ({ randomUUID: () => "new-id" }));
jest.mock("expo-image-picker", () => ({}));
jest.mock("expo-file-system", () => ({ File: class {} }));
jest.mock("../src/gate/photos", () => ({}));
jest.mock("../src/features/api", () => ({
  useGet: (path: string | null) => ({
    data: path?.endsWith("/requests/q1") ? mockRequest : path?.endsWith("/categories") ? [] : undefined,
    isPending: false,
    error: null,
    refetch: () => undefined,
  }),
  usePages: (path: string, query: Record<string, unknown>) => {
    mockLists.push(query);
    return { items: [], isPending: false, error: null };
  },
  useSend: (send: (value: unknown) => Promise<unknown>) => ({ mutateAsync: send, mutate: send, error: null }),
}));
jest.mock("../src/session", () => ({
  api: (path: string, options?: unknown) => mockApi(path, options),
  useProfiles: () => ({
    me: { user: { id: "me" }, societies: [{ id: "s1", roles: [], flats: [] }] },
    profile: null,
  }),
}));

const request = (patch: Partial<RequestDetail> = {}, allowed: Partial<RequestDetail["allowed"]> = {}) =>
  ({
    id: "q1",
    number: 4,
    title: "Tap leaks",
    status: "assigned",
    priority: "normal",
    waiting_for: null,
    is_overdue: false,
    place: "B-203",
    category: "Plumbing",
    due_at: "2026-12-29T12:00:00Z",
    expected_on: null,
    version: 3,
    category_id: "c",
    worker_name: "Ramesh",
    worker_user_id: "w1",
    raised_by: "Meera",
    raised_by_user_id: "u1",
    description: null,
    rating: null,
    closes_at: null,
    timeline: [
      { id: "1", kind: "created", note: "first note", photos: [], by: "Meera", by_user_id: "u1", at: "2026-12-27T10:00:00Z", is_internal: false },
      { id: "2", kind: "comment", note: "second note", photos: [], by: "Ramesh", by_user_id: "w1", at: "2026-12-28T10:00:00Z", is_internal: false },
    ],
    ...patch,
    allowed: { assign: false, statuses: [], reopen: false, rate: false, comment_internally: false, ...allowed },
  }) as unknown as RequestDetail;

beforeEach(() => {
  mockApi.mockClear();
  mockLists.length = 0;
});

describe("a request's page", () => {
  it("puts the next steps before the history and the comment form, and cancel last", async () => {
    mockRequest = request({}, { statuses: ["visited", "cancelled"] });
    const page = await render(createElement(RequestScreen));
    const text = page.text();
    const order = ["Mark as visited", "second note", "first note", "Add a comment", "Cancel request"].map((s) =>
      text.indexOf(s),
    );
    expect(order).toEqual([...order].sort((a, b) => a - b));
    expect(order[0]).toBeGreaterThan(-1);
    expect(page.field("Note")).toBeUndefined();
    await page.press("Add a comment");
    expect(page.field("Note")).toBeDefined();
  });

  it("asks what is still wrong after Not fixed, and says when it closes by itself", async () => {
    mockRequest = request(
      { status: "done", closes_at: "2026-12-31T12:00:00Z" },
      { statuses: ["closed"], reopen: true },
    );
    const page = await render(createElement(RequestScreen));
    expect(page.text()).toContain("Closes by itself on 31 Dec if you do not answer");
    expect(page.pressable("Yes, it is fixed")).toBeDefined();
    await page.press("Not fixed");
    await page.type("What is still wrong?", "Still dripping");
    await page.press("Send");
    expect(mockApi).toHaveBeenCalledWith("/api/societies/s1/requests/q1/reopen", {
      method: "POST",
      body: { version: 3, note: "Still dripping" },
    });
  });
});

it("says what is missing from a new request instead of greying out Send", async () => {
  const page = await render(createElement(NewRequest));
  expect(page.text()).not.toContain("Choose the kind of work");
  await page.press("Send request");
  expect(page.text()).toContain("Choose the kind of work");
  expect(page.text()).toContain("Write a short title");
  expect(mockApi).not.toHaveBeenCalled();
});

it("can remove a chosen photo", async () => {
  const onChange = jest.fn();
  const value = [
    { key: "a", uri: "file:///a.jpg" },
    { key: "b", uri: "file:///b.jpg" },
  ];
  const page = await render(createElement(PhotoPicker, { value, onChange }));
  await page.press("Remove");
  expect(onChange).toHaveBeenCalledWith([value[1]]);
});

it("asks for the staff lists longest overdue first", async () => {
  for (const Home of [WorkerHome, SecretaryHome, OfficeHome]) {
    mockLists.length = 0;
    await render(createElement(Home, { societyId: "s1" }));
    expect(mockLists.length).toBeGreaterThan(0);
    for (const query of mockLists) expect(query.sort).toBe("due");
  }
});
