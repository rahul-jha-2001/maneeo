import { createContext, useContext } from "react";

import type { Schemas } from "../api/types";

export const MeContext = createContext<Schemas["Me"] | null>(null);
export const LogoutContext = createContext<() => void>(() => {});

export function useMe() {
  const me = useContext(MeContext);
  if (!me) throw new Error("Not logged in");
  return me;
}
