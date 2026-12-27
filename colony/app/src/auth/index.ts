import type { AuthProvider } from "./AuthProvider";

function pick(): AuthProvider {
  // ``__DEV__`` is false in release builds, so the dev login is not even bundled there.
  if (__DEV__ && process.env.EXPO_PUBLIC_DEV_LOGIN === "1") {
    return (require("./dev") as typeof import("./dev")).devAuth;
  }
  return (require("./firebase") as typeof import("./firebase")).firebaseAuth;
}

export const auth = pick();
