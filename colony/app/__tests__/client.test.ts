import { createApi, NetworkError } from "../src/api/client";

const api = (status: number, body: string) =>
  createApi({
    baseUrl: "http://x",
    headers: async () => ({}),
    fetchImpl: (async () => ({ status, text: async () => body })) as unknown as typeof fetch,
  });

describe("api client", () => {
  it("turns the server's error shape into an ApiError", async () => {
    const body = JSON.stringify({ error: { code: "wrong_pin", message: "Wrong PIN" } });
    await expect(api(401, body)("/a")).rejects.toMatchObject({ status: 401, code: "wrong_pin" });
  });

  it("treats a proxy or captive portal page as no connection", async () => {
    await expect(api(200, "<html>")("/a")).rejects.toBeInstanceOf(NetworkError);
  });

  it("accepts an empty answer", async () => {
    await expect(api(204, "")("/a")).resolves.toBeUndefined();
  });
});
