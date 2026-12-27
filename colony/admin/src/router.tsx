import {
  createRootRoute,
  createRoute,
  createRouter,
  Navigate,
  type RouterHistory,
} from "@tanstack/react-router";
import type { ComponentType } from "react";
import { useTranslation } from "react-i18next";

import { Members, Properties } from "./pages/Builder";
import { Bills } from "./pages/Bills";
import { Charges } from "./pages/Charges";
import { ChatReports } from "./pages/ChatReports";
import { DailyHelp } from "./pages/DailyHelp";
import { Dues } from "./pages/Dues";
import { Expenses } from "./pages/Expenses";
import { FlatDetail } from "./pages/FlatDetail";
import { FlatDues } from "./pages/FlatDues";
import { Flats } from "./pages/Flats";
import { Gate, type GateSearch } from "./pages/Gate";
import { GateDetail } from "./pages/GateDetail";
import { GatePhones } from "./pages/GatePhones";
import { Import } from "./pages/Import";
import { Notices } from "./pages/Notices";
import { Payments } from "./pages/Payments";
import { RequestDetail } from "./pages/RequestDetail";
import { Requests, STATUSES, type RequestSearch } from "./pages/Requests";
import { Settings } from "./pages/Settings";
import { Staff } from "./pages/Staff";
import { Today } from "./pages/Today";
import { useMe } from "./shell/me";
import { workSocieties, type PageName } from "./shell/menu";
import { Allowed, Shell } from "./shell/Shell";
import { useSociety } from "./shell/society";
import { Empty } from "./ui/components";

function Home() {
  const { t } = useTranslation();
  const me = useMe();
  if (me.organizations.length > 0) return <Navigate to="/builder" replace />;
  const first = workSocieties(me)[0];
  if (first) return <Navigate to="/p/$societyId" params={{ societyId: first.id }} replace />;
  return <Empty>{t("home.noWork")}</Empty>;
}

/** Everyone starts on the first page they may open. */
function Start() {
  const { society, access } = useSociety();
  const to = access.isOffice
    ? "/p/$societyId/today"
    : access.isSecretary
      ? "/p/$societyId/requests"
      : "/p/$societyId/dues";
  return <Navigate to={to} params={{ societyId: society.id }} replace />;
}

const guard = (page: PageName, Page: ComponentType) =>
  function Guarded() {
    return (
      <Allowed page={page}>
        <Page />
      </Allowed>
    );
  };

const text = (value: unknown) => (typeof value === "string" && value ? value : undefined);
const flag = (value: unknown) => (value === true ? true : undefined);

const root = createRootRoute();
const shell = createRoute({ getParentRoute: () => root, id: "shell", component: Shell });
const home = createRoute({ getParentRoute: () => shell, path: "/", component: Home });
const builder = createRoute({ getParentRoute: () => shell, path: "/builder", component: Properties });
const members = createRoute({
  getParentRoute: () => shell,
  path: "/builder/$organizationId/members",
  component: Members,
});

const at = <const P extends string>(path: P, page: PageName, Page: ComponentType) =>
  createRoute({ getParentRoute: () => shell, path, component: guard(page, Page) });

const requests = createRoute({
  getParentRoute: () => shell,
  path: "/p/$societyId/requests",
  component: guard("requests", Requests),
  validateSearch: (s: Record<string, unknown>): RequestSearch => ({
    view: s.view === "list" || s.view === "board" ? s.view : undefined,
    status: STATUSES.find((value) => value === s.status),
    category: text(s.category),
    overdue: flag(s.overdue),
  }),
});
const gate = createRoute({
  getParentRoute: () => shell,
  path: "/p/$societyId/gate",
  component: guard("gate", Gate),
  validateSearch: (s: Record<string, unknown>): GateSearch => ({
    from: text(s.from),
    to: text(s.to),
    flat: text(s.flat),
    kind: text(s.kind) as GateSearch["kind"],
    flagged: flag(s.flagged),
  }),
});

const routeTree = root.addChildren([
  shell.addChildren([
    home,
    builder,
    members,
    createRoute({ getParentRoute: () => shell, path: "/p/$societyId", component: Start }),
    at("/p/$societyId/today", "today", Today),
    requests,
    at("/p/$societyId/requests/$requestId", "requests", RequestDetail),
    at("/p/$societyId/notices", "notices", Notices),
    at("/p/$societyId/chat-reports", "chat-reports", ChatReports),
    gate,
    at("/p/$societyId/gate/$visitId", "gate", GateDetail),
    at("/p/$societyId/flats", "flats", Flats),
    at("/p/$societyId/flats/$flatId", "flats", FlatDetail),
    at("/p/$societyId/import", "import", Import),
    at("/p/$societyId/dues", "dues", Dues),
    at("/p/$societyId/dues/$flatId", "dues", FlatDues),
    at("/p/$societyId/bills", "bills", Bills),
    at("/p/$societyId/payments", "payments", Payments),
    at("/p/$societyId/expenses", "expenses", Expenses),
    at("/p/$societyId/charges", "charges", Charges),
    at("/p/$societyId/staff", "staff", Staff),
    at("/p/$societyId/daily-help", "daily-help", DailyHelp),
    at("/p/$societyId/gate-phones", "gate-phones", GatePhones),
    at("/p/$societyId/settings", "settings", Settings),
  ]),
]);

export function makeRouter(history?: RouterHistory) {
  return createRouter({ routeTree, history });
}

declare module "@tanstack/react-router" {
  interface Register {
    router: ReturnType<typeof makeRouter>;
  }
}
