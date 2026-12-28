import { useQuery } from "@tanstack/react-query";
import { Link, Outlet, useNavigate, useParams, useRouterState } from "@tanstack/react-router";
import { useContext, useEffect, useRef, useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call } from "../api/client";
import type { Schemas } from "../api/types";
import i18n from "../i18n";
import { useTrail } from "../ui/BackLink";
import { Empty, Loaded } from "../ui/components";
import { errorText } from "../ui/errors";
import { FormError } from "../ui/form";
import { say } from "../ui/status";
import { useAction } from "../ui/hooks";
import { LogoutContext, useMe } from "./me";
import { accessFor, MONEY_PAGES, pagesFor, workSocieties, type PageName } from "./menu";
import { Society, useSociety } from "./society";

/** The frame around every page: property switcher, menu, language and log out. */
export function Shell() {
  const { t } = useTranslation();
  const me = useMe();
  const { societyId } = useParams({ strict: false });
  const society = useQuery({
    queryKey: ["society", societyId],
    enabled: societyId !== undefined,
    queryFn: () =>
      call(
        api.GET("/api/societies/{society_id}", {
          params: { path: { society_id: societyId ?? "" } },
        }),
      ),
  });
  const access = societyId ? accessFor(me, societyId) : null;

  return (
    <div className="shell">
      <a className="skip" href="#page">
        {t("nav.skip")}
      </a>
      <Sidebar societyId={societyId} pages={access ? pagesFor(access).map((p) => p.page) : []} />
      <main id="page" tabIndex={-1}>
        {societyId === undefined ? (
          <Outlet />
        ) : (
          <Loaded query={society}>
            {(data) =>
              access && pagesFor(access).length > 0 ? (
                <Society.Provider value={{ society: data, access }}>
                  <Outlet key={data.id} />
                </Society.Provider>
              ) : (
                <Empty>{t("home.noWork")}</Empty>
              )
            }
          </Loaded>
        )}
      </main>
    </div>
  );
}

/** Stops a page the menu would not show from being opened by its address. */
export function Allowed({ page, children }: { page: PageName; children: React.ReactNode }) {
  const { t } = useTranslation();
  const { access } = useSociety();
  if (!pagesFor(access).some((p) => p.page === page)) return <Empty>{t("home.notAllowed")}</Empty>;
  return (
    <>
      {MONEY_PAGES.includes(page) && <MoneyTabs />}
      {children}
    </>
  );
}

function MoneyTabs() {
  const { t } = useTranslation();
  const { society } = useSociety();
  return (
    <nav className="tabs" aria-label={t("nav.money")}>
      {MONEY_PAGES.map((page) => (
        <Link key={page} to={`/p/$societyId/${page}`} params={{ societyId: society.id }}>
          {t(`nav.${page}`)}
        </Link>
      ))}
    </nav>
  );
}

export function Sidebar({ societyId, pages }: { societyId?: string; pages: PageName[] }) {
  const { t } = useTranslation();
  const me = useMe();
  const logout = useContext(LogoutContext);
  const navigate = useNavigate();
  const path = useRouterState({ select: (s) => s.location.pathname });
  // Kept here: redrawing the page on every change of address would repeat its redirects.
  useTrail();
  // What was said belongs to the page it was done on.
  useEffect(() => say(""), [path]);
  const [openAt, setOpenAt] = useState<string | null>(null);
  // The menu is open only for the page it was opened on, so choosing a link closes it.
  const open = openAt === path;
  const menuButton = useRef<HTMLButtonElement>(null);
  const language = useAction(async (next: Schemas["UpdateMe"]["language"]) => {
    await i18n.changeLanguage(next ?? "en");
    await call(api.PATCH("/api/me", { body: { language: next } }));
  });
  const societies = workSocieties(me);

  return (
    <header
      className="sidebar"
      onKeyDown={(event) => {
        if (event.key !== "Escape" || !open) return;
        setOpenAt(null);
        menuButton.current?.focus();
      }}
    >
      <div className="brand">
        <span>Maneeo Colony</span>
        <button
          ref={menuButton}
          type="button"
          className="menu-button"
          aria-expanded={open}
          aria-controls="menu"
          onClick={() => setOpenAt(open ? null : path)}
        >
          {t("nav.menu")}
        </button>
      </div>
      {societies.length === 1 && societies[0]?.id === societyId ? (
        <p className="society">{societies[0]?.name}</p>
      ) : societies.length > 0 ? (
        <label className="switcher">
          <span>{t("nav.property")}</span>
          <select
            value={societyId ?? ""}
            onChange={(e) => {
              if (e.target.value) {
                void navigate({ to: "/p/$societyId", params: { societyId: e.target.value } });
              }
            }}
          >
            {!societyId && <option value="" />}
            {societies.map((s) => (
              <option key={s.id} value={s.id}>
                {s.name}
              </option>
            ))}
          </select>
        </label>
      ) : null}
      <div id="menu" className={open ? "menu open" : "menu"}>
        <nav aria-label={t("nav.menu")}>
          {societyId &&
            pages
              .filter((page) => page === MONEY_PAGES[0] || !MONEY_PAGES.includes(page))
              .map((page) => {
                const money = MONEY_PAGES.includes(page);
                const inMoney = money && MONEY_PAGES.some((p) => path.split("/")[3] === p);
                return (
                  <Link
                    key={page}
                    to={`/p/$societyId/${page}`}
                    params={{ societyId }}
                    className={inMoney ? "active" : undefined}
                  >
                    {t(money ? "nav.money" : `nav.${page}`)}
                  </Link>
                );
              })}
        </nav>
        <label className="switcher">
          <span>{t("nav.language")}</span>
          <select
            value={i18n.language}
            onChange={(e) => language.mutate(e.target.value as "en" | "hi")}
          >
            <option value="en">English</option>
            <option value="hi">हिन्दी</option>
          </select>
        </label>
        <FormError message={language.error ? errorText(t, language.error) : null} />
        <p className="who">{me.user.name || me.user.phone}</p>
        <button type="button" onClick={logout}>
          {t("nav.logout")}
        </button>
      </div>
    </header>
  );
}
