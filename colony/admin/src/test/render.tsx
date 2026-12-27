import { render } from "@testing-library/react";

import { App } from "../App";
import type { AuthProvider } from "../auth/types";

export const fakeAuth: AuthProvider = {
  watch: (onChange) => {
    onChange(true);
    return () => {};
  },
  sendCode: () => Promise.resolve(null),
  getToken: () => Promise.resolve("token-1"),
  logout: () => Promise.resolve(),
};

export function openAt(path: string) {
  window.history.pushState(null, "", path);
  return render(<App auth={fakeAuth} />);
}
