import {
  createRootRoute,
  createRoute,
  createRouter,
  Link,
  Navigate,
  type RouterHistory,
} from "@tanstack/react-router";
import type { ComponentType } from "react";
import { useTranslation } from "react-i18next";

import { Attendance } from "./pages/Attendance";
import { Bills } from "./pages/Bills";
import { Charges } from "./pages/Charges";
import { DailyHelp } from "./pages/DailyHelp";
import { Dues, type DuesSearch } from "./pages/Dues";
import { FlatDetail } from "./pages/FlatDetail";
import { FlatDues } from "./pages/FlatDues";
import { Flats } from "./pages/Flats";
import { Gate, type GateSearch } from "./pages/Gate";
import { GateDetail } from "./pages/GateDetail";
import { GatePhones } from "./pages/GatePhones";
import { Import } from "./pages/Import";
import { Notices } from "./pages/Notices";
import { Parking } from "./pages/Parking";
import { Payments } from "./pages/Payments";
import { Person } from "./pages/Person";
import { RequestDetail } from "./pages/RequestDetail";
import { Requests, STATUSES, type RequestSearch } from "./pages/Requests";
import { Settings } from "./pages/Settings";
import { Staff } from "./pages/Staff";
import { useMe } from "./shell/me";
import { startPage, workSocieties, type PageName } from "./shell/menu";
import { Allowed, Shell } from "./shell/Shell";
import { useSociety } from "./shell/society";
import { Empty, PageHead } from "./ui/components";

function Home() {
  const { t } = useTranslation();
  const me = useMe();
  const first = workSocieties(me)[0];
  if (first) return <Navigate to="/p/$societyId" params={{ societyId: first.id }} replace />;
  return <Empty>{t("home.noWork")}</Empty>;
}

/** Everyone starts on the first page they may open. */
function Start() {
  const { society, access } = useSociety();
  // The frame shows this only to someone with a page.
  const to = `/p/$societyId/${startPage(access)}` as const;
  return <Navigate to={to} params={{ societyId: society.id }} replace />;
}

function NotFound() {
  const { t } = useTranslation();
  return (
    <>
      <PageHead title={t("home.noPage")} />
      <Link to="/">{t("common.toStart")}</Link>
    </>
  );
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

const dues = createRoute({
  getParentRoute: () => shell,
  path: "/p/$societyId/dues",
  component: guard("dues", Dues),
  validateSearch: (s: Record<string, unknown>): DuesSearch => ({
    owing: flag(s.owing),
    find: text(s.find),
  }),
});

const routeTree = root.addChildren([
  shell.addChildren([
    home,
    createRoute({ getParentRoute: () => shell, path: "/p/$societyId", component: Start }),
    requests,
    createRoute({
      getParentRoute: () => shell,
      path: "/p/$societyId/people/$userId",
      component: Person,
    }),
    at("/p/$societyId/requests/$requestId", "requests", RequestDetail),
    at("/p/$societyId/notices", "notices", Notices),
    gate,
    at("/p/$societyId/gate/$visitId", "gate", GateDetail),
    at("/p/$societyId/flats", "flats", Flats),
    at("/p/$societyId/flats/$flatId", "flats", FlatDetail),
    at("/p/$societyId/parking", "parking", Parking),
    at("/p/$societyId/import", "import", Import),
    dues,
    at("/p/$societyId/dues/$flatId", "dues", FlatDues),
    at("/p/$societyId/bills", "bills", Bills),
    at("/p/$societyId/payments", "payments", Payments),
    at("/p/$societyId/charges", "charges", Charges),
    at("/p/$societyId/staff", "staff", Staff),
    at("/p/$societyId/attendance", "attendance", Attendance),
    at("/p/$societyId/daily-help", "daily-help", DailyHelp),
    at("/p/$societyId/gate-phones", "gate-phones", GatePhones),
    at("/p/$societyId/settings", "settings", Settings),
  ]),
]);

export function makeRouter(history?: RouterHistory) {
  return createRouter({ routeTree, history, defaultNotFoundComponent: NotFound });
}

declare module "@tanstack/react-router" {
  interface Register {
    router: ReturnType<typeof makeRouter>;
  }
}
