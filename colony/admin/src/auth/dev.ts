import type { AuthProvider } from "./types";

// Development server only. Kept in sessionStorage so it ends with the tab.
const KEY = "dev-login-phone";

export function createDevAuth(): AuthProvider {
  let listener: (loggedIn: boolean) => void = () => {};
  return {
    watch(onChange) {
      listener = onChange;
      onChange(sessionStorage.getItem(KEY) !== null);
      return () => {};
    },
    sendCode(phone) {
      sessionStorage.setItem(KEY, phone);
      listener(true);
      return Promise.resolve(null);
    },
    getToken() {
      const phone = sessionStorage.getItem(KEY);
      return Promise.resolve(phone ? `fake-token:${phone.replace(/\D/g, "")}:${phone}` : null);
    },
    logout() {
      sessionStorage.removeItem(KEY);
      listener(false);
      return Promise.resolve();
    },
  };
}
