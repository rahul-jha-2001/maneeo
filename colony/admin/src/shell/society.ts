import { createContext, useContext } from "react";

import type { Schemas } from "../api/types";

export interface SocietyContext {
  society: Schemas["SocietyOut"];
  access: Access;
}

export interface Access {
  isAdmin: boolean;
  isOffice: boolean;
  isSecretary: boolean;
  canSeeMoney: boolean;
  canEditMoney: boolean;
  /** The blocks a secretary looks after. */
  blockIds: string[];
}

export const Society = createContext<SocietyContext | null>(null);

export function useSociety(): SocietyContext {
  const value = useContext(Society);
  if (!value) throw new Error("No property selected");
  return value;
}
