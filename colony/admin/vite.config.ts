import react from "@vitejs/plugin-react";
import { loadEnv } from "vite";
import { defineConfig } from "vitest/config";

export default defineConfig(({ command, mode }) => {
  const env = loadEnv(mode, process.cwd(), "VITE_");
  return {
    plugins: [react()],
    define: {
      // Only the dev server can switch this on. Every build gets `false`, whatever the mode,
      // NODE_ENV or environment variables say.
      __DEV_LOGIN__: JSON.stringify(command === "serve" && env.VITE_DEV_LOGIN === "1"),
    },
    server: {
      proxy: { "/api": "http://localhost:8082" },
      fs: { allow: [".."] },
    },
    test: {
      environment: "jsdom",
      setupFiles: ["src/test/setup.ts"],
      maxWorkers: 2,
    },
  };
});
