import type * as FirebaseAuth from "@react-native-firebase/auth";

import { ApiError } from "../api/client";
import type { AuthProvider } from "./AuthProvider";

// Loaded when first needed: a build without the Firebase files must still start.
function load() {
  try {
    const lib = require("@react-native-firebase/auth") as typeof FirebaseAuth;
    return { lib, auth: lib.getAuth() };
  } catch {
    throw new ApiError(0, "no_firebase", "Firebase is not configured");
  }
}

let confirmation: FirebaseAuth.ConfirmationResult | null = null;

export const firebaseAuth: AuthProvider = {
  needsCode: true,
  restore: async () => {
    try {
      const { auth } = load();
      await auth.authStateReady();
      return auth.currentUser !== null;
    } catch {
      return false;
    }
  },
  sendCode: async (phone) => {
    const { lib, auth } = load();
    confirmation = await lib.signInWithPhoneNumber(auth, phone);
  },
  confirm: async (code) => {
    const { auth } = load();
    // Android can read the SMS by itself and sign in before the code is typed.
    if (auth.currentUser) return;
    try {
      await confirmation?.confirm(code);
    } catch {
      throw new ApiError(0, "wrong_code", "Wrong code");
    }
  },
  getToken: async () => (await load().auth.currentUser?.getIdToken()) ?? null,
  signOut: async () => {
    const { lib, auth } = load();
    if (auth.currentUser) await lib.signOut(auth);
  },
  deleteLogin: async () => {
    const { lib, auth } = load();
    try {
      await auth.currentUser?.delete();
    } catch {
      // Firebase wants a recent login to delete; the account data is already gone.
      await lib.signOut(auth);
    }
  },
};
