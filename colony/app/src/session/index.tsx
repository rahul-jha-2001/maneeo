import { useQuery, useQueryClient } from "@tanstack/react-query";
import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from "react";

import { createApi, type Api } from "../api/client";
import type { Me } from "../api/types";
import { auth } from "../auth";
import { API_URL } from "../config";
import { loadGatePhone, type GatePhone } from "../gate/runtime";
import { buildProfiles, pickProfile, type Profile } from "../home/profiles";
import i18n from "../i18n";
import { stopPush } from "../push";
import { storage } from "../storage";

export const api: Api = createApi({
  baseUrl: API_URL,
  headers: async (): Promise<Record<string, string>> => {
    const token = await auth.getToken();
    return token ? { Authorization: `Bearer ${token}` } : {};
  },
});

export type Mode = "loading" | "signedOut" | "signedIn" | "gate";

type Session = {
  mode: Mode;
  gatePhone: GatePhone | null;
  becameGatePhone: (phone: GatePhone) => void;
  signedIn: () => void;
  logout: () => Promise<void>;
  /** Forget the login on this phone after the account was deleted. */
  forget: () => Promise<void>;
  profileKey: string | null;
  setProfileKey: (key: string) => void;
};

const SessionContext = createContext<Session | null>(null);

export function useSession(): Session {
  const session = useContext(SessionContext);
  if (!session) throw new Error("no session");
  return session;
}

export function SessionProvider({ children }: { children: ReactNode }) {
  const client = useQueryClient();
  const [mode, setMode] = useState<Mode>("loading");
  const [gatePhone, setGatePhone] = useState<GatePhone | null>(null);
  const [profileKey, setKey] = useState<string | null>(null);

  useEffect(() => {
    void (async () => {
      const phone = await loadGatePhone();
      const language = await storage.get("language");
      if (language) await i18n.changeLanguage(language);
      if (phone) {
        setGatePhone(phone);
        setMode("gate");
        return;
      }
      setKey(await storage.get("profile"));
      setMode((await auth.restore()) ? "signedIn" : "signedOut");
    })().catch(() => setMode("signedOut"));
  }, []);

  const value = useMemo<Session>(() => {
    const forget = async () => {
      client.clear();
      await storage.remove("profile");
      setKey(null);
      setMode("signedOut");
    };
    return {
      mode,
      gatePhone,
      profileKey,
      forget,
      becameGatePhone: (phone) => {
        setGatePhone(phone);
        setMode("gate");
      },
      signedIn: () => setMode("signedIn"),
      logout: async () => {
        // Best effort: logging out must work without internet.
        await stopPush(api).catch(() => undefined);
        await auth.signOut().catch(() => undefined);
        await forget();
      },
      setProfileKey: (key) => {
        setKey(key);
        void storage.set("profile", key);
      },
    };
  }, [client, mode, gatePhone, profileKey]);

  return <SessionContext.Provider value={value}>{children}</SessionContext.Provider>;
}

/** Creates the account on the first call and accepts pending invites. */
export function useMeQuery() {
  const query = useQuery({
    queryKey: ["me"],
    queryFn: async () => {
      const me = await api<Me>("/api/auth/session", { method: "POST" });
      // A language chosen on the login screen wins over the account's old one.
      const picked = await storage.get("language_picked");
      if (!picked) return me;
      await storage.remove("language_picked");
      return picked === me.user.language
        ? me
        : api<Me>("/api/me", { method: "PATCH", body: { language: picked } });
    },
    staleTime: 60_000,
  });
  const language = query.data?.user.language;
  useEffect(() => {
    if (!language) return;
    void i18n.changeLanguage(language);
    void storage.set("language", language);
  }, [language]);
  return query;
}

export function useProfiles(): { me: Me | undefined; profiles: Profile[]; profile: Profile | null } {
  const me = useMeQuery().data;
  const { profileKey } = useSession();
  const profiles = me ? buildProfiles(me) : [];
  return { me, profiles, profile: pickProfile(profiles, profileKey) };
}
