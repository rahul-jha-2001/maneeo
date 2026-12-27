import { storage } from "../storage";
import type { AuthProvider } from "./AuthProvider";

const KEY = "dev_phone";

/** Matches the backend's fake verifier. Only ever loaded in a development build. */
export const devAuth: AuthProvider = {
  needsCode: false,
  restore: async () => (await storage.get(KEY)) !== null,
  sendCode: (phone) => storage.set(KEY, phone),
  confirm: async () => undefined,
  getToken: async () => {
    const phone = await storage.get(KEY);
    return phone ? `fake-token:${phone.replace(/\D/g, "")}:${phone}` : null;
  },
  signOut: () => storage.remove(KEY),
  deleteLogin: () => storage.remove(KEY),
};
