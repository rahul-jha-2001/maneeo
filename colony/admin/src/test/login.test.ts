/// <reference types="node" />
import { readdirSync, readFileSync } from "node:fs";

import type { ConfigEnv, UserConfig } from "vite";
import { afterEach, describe, expect, it, vi } from "vitest";

import config from "../../vite.config";
import { createDevAuth } from "../auth/dev";
import { looksLikePhone, normalizePhone } from "../auth/phone";
import i18n from "../i18n";

const devLogin = (env: ConfigEnv) =>
  (config as (env: ConfigEnv) => UserConfig)(env).define?.__DEV_LOGIN__;

afterEach(() => vi.unstubAllEnvs());

describe("development login", () => {
  it("can be switched on for the dev server only, never for a build", () => {
    vi.stubEnv("VITE_DEV_LOGIN", "1");
    expect(devLogin({ command: "serve", mode: "development" })).toBe("true");
    expect(devLogin({ command: "build", mode: "production" })).toBe("false");
    expect(devLogin({ command: "build", mode: "development" })).toBe("false");
  });

  it("builds the token from the phone number alone", async () => {
    const auth = createDevAuth();
    await auth.sendCode("+919000000001");
    expect(await auth.getToken()).toBe("fake-token:919000000001:+919000000001");
    await auth.logout();
    expect(await auth.getToken()).toBeNull();
  });
});

describe("phone numbers", () => {
  it("accepts the ways people write them", () => {
    for (const raw of ["9000000001", "090000 00001", "+91 90000-00001", "919000000001"]) {
      expect(normalizePhone(raw)).toBe("+919000000001");
    }
    expect(normalizePhone("+1 9000000001")).toBeNull();
    expect(looksLikePhone("Flat B-203")).toBe(false);
  });
});

describe("words", () => {
  it("has a translation for every key written in the code", () => {
    const sources = readdirSync("src", { recursive: true, encoding: "utf8" })
      .filter((f) => /\.tsx?$/.test(f) && !f.startsWith("test"))
      .map((f) => readFileSync(`src/${f}`, "utf8"))
      .join("\n");
    const keys = [...sources.matchAll(/(?:\bt\(|error=\{[^}]*\? )"([a-z]+\.[\w.-]+)"/g)].map(
      (m) => m[1] as string,
    );
    const fromSchemas = [...sources.matchAll(/"(errors\.\w+|gate\.badRange)"/g)].map(
      (m) => m[1] as string,
    );
    expect(keys.length).toBeGreaterThan(100);
    const missing = [...keys, ...fromSchemas].filter((k) => !i18n.exists(k, { count: 1 }));
    expect(missing).toEqual([]);
  });
});
