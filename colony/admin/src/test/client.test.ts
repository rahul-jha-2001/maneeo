import { describe, expect, it, vi } from "vitest";

import { api, ApiError, call, configureApi } from "../api/client";
import i18n from "../i18n";
import { errorText } from "../ui/errors";
import { apiError, serve } from "./server";

const getMe = () => call(api.GET("/api/me"));

describe("API client errors", () => {
  it("sends the login token", async () => {
    configureApi({ getToken: async () => "abc", onUnauthorized: () => {} });
    const sent = serve({ "GET /api/me": {} });
    await getMe();
    expect(sent[0]?.auth).toBe("Bearer abc");
  });

  it("keeps the server's code, message and status", async () => {
    serve({ "GET /api/me": apiError(409, "last_admin", "No") });
    await expect(getMe()).rejects.toMatchObject({ status: 409, code: "last_admin" });
  });

  it("says there is no connection when the request never arrives", async () => {
    vi.stubGlobal("fetch", () => Promise.reject(new TypeError("failed")));
    const error = await getMe().catch((e: unknown) => e);
    expect(error).toMatchObject({ status: 0, code: "offline" });
    expect(errorText(i18n.t, error)).toMatch(/No connection/);
  });

  it("logs out when the server refuses the login", async () => {
    const onUnauthorized = vi.fn();
    configureApi({ getToken: async () => null, onUnauthorized });
    serve({ "GET /api/me": apiError(401, "invalid_auth_token") });
    await expect(getMe()).rejects.toBeInstanceOf(ApiError);
    expect(onUnauthorized).toHaveBeenCalledOnce();
  });

  it("words errors plainly, and never shows a server crash message", () => {
    expect(errorText(i18n.t, new ApiError(409, "request_changed", "x"))).toMatch(/Someone else/);
    expect(errorText(i18n.t, new ApiError(422, "new_code", "Flat is in use"))).toBe("Flat is in use");
    expect(errorText(i18n.t, new ApiError(500, "internal_error", "trace"))).not.toMatch(/trace/);
  });
});
