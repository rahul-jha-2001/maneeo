import type { AuthProvider } from "./types";

export async function createAuthProvider(): Promise<AuthProvider> {
  if (__DEV_LOGIN__) return (await import("./dev")).createDevAuth();
  return (await import("./firebase")).createFirebaseAuth();
}
