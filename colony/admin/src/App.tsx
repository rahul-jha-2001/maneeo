import { QueryClient, QueryClientProvider, useQuery } from "@tanstack/react-query";
import { RouterProvider } from "@tanstack/react-router";
import { useEffect, useState } from "react";
import { useTranslation } from "react-i18next";

import { api, ApiError, call, configureApi } from "./api/client";
import { Login } from "./auth/Login";
import type { AuthProvider } from "./auth/types";
import i18n, { takePicked } from "./i18n";
import { makeRouter } from "./router";
import { LogoutContext, MeContext } from "./shell/me";
import { Failed, Loading } from "./ui/components";

export function makeQueryClient() {
  return new QueryClient({
    defaultOptions: {
      queries: {
        staleTime: 10_000,
        // Retrying helps only when the answer might differ.
        retry: (count, error) =>
          count < 2 && error instanceof ApiError && (error.status === 0 || error.status >= 500),
      },
    },
  });
}

export function App({ auth }: { auth: AuthProvider }) {
  const [loggedIn, setLoggedIn] = useState<boolean | null>(null);
  const [client] = useState(makeQueryClient);
  const [router] = useState(() => makeRouter());

  useEffect(() => {
    configureApi({
      getToken: () => auth.getToken(),
      onUnauthorized: () => void auth.logout(),
    });
    return auth.watch((value) => {
      // Nothing of one person stays around for the next.
      if (!value) client.clear();
      setLoggedIn(value);
    });
  }, [auth, client]);

  if (loggedIn === null) return <Loading />;
  if (!loggedIn) return <Login auth={auth} />;
  const logout = () => {
    void router.navigate({ to: "/" });
    void auth.logout();
  };
  return (
    <QueryClientProvider client={client}>
      <LogoutContext.Provider value={logout}>
        <Session router={router} logout={logout} />
      </LogoutContext.Provider>
    </QueryClientProvider>
  );
}

function Session({ router, logout }: { router: ReturnType<typeof makeRouter>; logout: () => void }) {
  const { t } = useTranslation();
  const me = useQuery({
    queryKey: ["me"],
    // The first call creates the account and accepts invites; later ones only read.
    queryFn: async ({ client }) => {
      if (client.getQueryData(["me"])) return call(api.GET("/api/me"));
      const found = await call(api.POST("/api/auth/session"));
      // A language chosen on the login page wins over the account's old one.
      const language = takePicked();
      if (!language || language === found.user.language) return found;
      // Failing to change it is no reason to keep anyone out.
      return call(api.PATCH("/api/me", { body: { language } })).catch(() => found);
    },
  });
  const language = me.data?.user.language;
  useEffect(() => {
    if (language) void i18n.changeLanguage(language);
  }, [language]);

  if (me.data) {
    return (
      <MeContext.Provider value={me.data}>
        <RouterProvider router={router} />
      </MeContext.Provider>
    );
  }
  if (me.error) {
    return (
      <main className="login">
        <Failed error={me.error} retry={() => void me.refetch()} />
        <button type="button" onClick={logout}>
          {t("nav.logout")}
        </button>
      </main>
    );
  }
  return <Loading />;
}
