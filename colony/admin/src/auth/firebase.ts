import { initializeApp } from "firebase/app";
import {
  getAuth,
  onAuthStateChanged,
  RecaptchaVerifier,
  signInWithPhoneNumber,
  signOut,
} from "firebase/auth";

import type { AuthProvider } from "./types";

export function createFirebaseAuth(): AuthProvider {
  const app = initializeApp({
    apiKey: import.meta.env.VITE_FIREBASE_API_KEY,
    authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN,
    projectId: import.meta.env.VITE_FIREBASE_PROJECT_ID,
    appId: import.meta.env.VITE_FIREBASE_APP_ID,
  });
  const auth = getAuth(app);
  let verifier: RecaptchaVerifier | null = null;

  return {
    watch: (onChange) => onAuthStateChanged(auth, (user) => onChange(user !== null)),
    async sendCode(phone) {
      verifier?.clear();
      const holder = document.getElementById("recaptcha");
      if (holder) holder.innerHTML = "";
      verifier = new RecaptchaVerifier(auth, "recaptcha", { size: "invisible" });
      const confirmation = await signInWithPhoneNumber(auth, phone, verifier);
      return async (code) => {
        await confirmation.confirm(code);
      };
    },
    getToken: async () => (await auth.currentUser?.getIdToken()) ?? null,
    logout: () => signOut(auth),
  };
}
