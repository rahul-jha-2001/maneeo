import type { UseInfiniteQueryResult, UseQueryResult } from "@tanstack/react-query";
import { useRouterState } from "@tanstack/react-router";
import { useEffect, useRef, useState, type ReactNode } from "react";
import { useTranslation } from "react-i18next";

import type { Schemas } from "../api/types";
import { ApiError } from "../api/client";
import { errorText } from "./errors";
import { StatusLine } from "./status";

/** The path whose heading was last shown; none on the first load. */
let shownAt: string | undefined;

/** Names the browser tab, and after a link is followed puts the keyboard on the new heading. */
function usePageTitle(title: string) {
  // The address of the page on screen. ``location`` changes while the old heading is still here.
  const path = useRouterState({ select: (s) => s.resolvedLocation?.pathname });
  const heading = useRef<HTMLHeadingElement>(null);
  useEffect(() => {
    document.title = `${title} – Maneeo Colony`;
    if (path === undefined) return;
    if (shownAt !== undefined && shownAt !== path) heading.current?.focus();
    shownAt = path;
  }, [title, path]);
  return heading;
}

export function PageHead({ title, children }: { title: string; children?: ReactNode }) {
  const heading = usePageTitle(title);
  return (
    <>
      <header className="page-head">
        <h1 ref={heading} tabIndex={-1}>
          {title}
        </h1>
        <div className="actions">{children}</div>
      </header>
      <StatusLine />
    </>
  );
}

/** A table that scrolls inside its own box when it is too wide. */
export function Table({ className, children }: { className?: string; children: ReactNode }) {
  return (
    <div className="table">
      <table role="table" className={className}>
        {children}
      </table>
    </div>
  );
}

/** The heading over a column of buttons, for those who cannot see the buttons. */
export function ActionsHeading() {
  const { t } = useTranslation();
  return (
    <th role="columnheader">
      <span className="sr-only">{t("common.actions")}</span>
    </th>
  );
}

export function Loading() {
  const { t } = useTranslation();
  return (
    <p className="state" role="status">
      {t("common.loading")}
    </p>
  );
}

export function Empty({ children }: { children: ReactNode }) {
  return <p className="state">{children}</p>;
}

export function Failed({ error, retry }: { error: unknown; retry: () => void }) {
  const { t } = useTranslation();
  return (
    <div className="alert" role="alert">
      <p>{errorText(t, error)}</p>
      {error instanceof ApiError && error.status === 404 ? (
        // Trying again cannot find what is not there.
        <a href="/">{t("common.toStart")}</a>
      ) : (
        <button type="button" onClick={retry}>
          {t("common.retry")}
        </button>
      )}
    </div>
  );
}

/** Loading and error states for one query; renders children once data is there. */
export function Loaded<T>({
  query,
  children,
}: {
  query: UseQueryResult<T>;
  children: (data: T) => ReactNode;
}) {
  if (query.data !== undefined) return <>{children(query.data)}</>;
  if (query.error) return <Failed error={query.error} retry={() => void query.refetch()} />;
  return <Loading />;
}

export function LoadedPages<T>({
  query,
  empty,
  children,
}: {
  query: UseInfiniteQueryResult<{ pages: { items: T[] }[] }>;
  /** Shown when there is nothing. Leave it out if the children say so themselves. */
  empty?: ReactNode;
  children: (items: T[]) => ReactNode;
}) {
  const { t } = useTranslation();
  if (!query.data) {
    if (query.error) return <Failed error={query.error} retry={() => void query.refetch()} />;
    return <Loading />;
  }
  const items = query.data.pages.flatMap((page) => page.items);
  if (items.length === 0 && empty !== undefined) return <Empty>{empty}</Empty>;
  return (
    <>
      {children(items)}
      {query.error && <Failed error={query.error} retry={() => void query.fetchNextPage()} />}
      {query.hasNextPage && (
        <button type="button" disabled={query.isFetching} onClick={() => void query.fetchNextPage()}>
          {t("common.more")}
        </button>
      )}
    </>
  );
}

const FIELD = "input:not([disabled]), select:not([disabled]), textarea:not([disabled])";

export function Dialog({
  title,
  onClose,
  isDirty,
  children,
}: {
  title: string;
  onClose: () => void;
  /** Leave out to count anything typed into a form here. */
  isDirty?: boolean;
  children: ReactNode;
}) {
  const { t } = useTranslation();
  const ref = useRef<HTMLDialogElement>(null);
  const keep = useRef<HTMLButtonElement>(null);
  const typed = useRef(false);
  const [asking, setAsking] = useState(false);
  useEffect(() => {
    const dialog = ref.current;
    if (!dialog) return;
    const opener = document.activeElement as HTMLElement | null;
    if (!dialog.open) dialog.showModal();
    // The first field, or what asks for it. It may arrive only with the data.
    const start = () => {
      const target = dialog.querySelector<HTMLElement>(`[data-autofocus], ${FIELD}`);
      target?.focus();
      return target !== null;
    };
    const wait = new MutationObserver(() => {
      if (start()) wait.disconnect();
    });
    if (!start()) wait.observe(dialog, { childList: true, subtree: true });
    return () => {
      wait.disconnect();
      dialog.close();
      (opener?.isConnected ? opener : document.querySelector<HTMLElement>("h1"))?.focus();
    };
  }, []);
  useEffect(() => {
    if (asking) keep.current?.focus();
  }, [asking]);

  const leave = () => {
    const dirty = isDirty ?? (typed.current && ref.current?.querySelector("form") != null);
    if (dirty) setAsking(true);
    else onClose();
  };
  const stay = () => {
    setAsking(false);
    ref.current?.querySelector<HTMLElement>(FIELD)?.focus();
  };
  return (
    <dialog
      ref={ref}
      aria-label={title}
      onInput={(event) => {
        // A box for finding something holds nothing that would be lost.
        if ((event.target as HTMLInputElement).type !== "search") typed.current = true;
      }}
      onKeyDown={(event) => {
        if (event.key !== "Escape") return;
        // Handled here: a browser may close on a second Esc without asking.
        event.preventDefault();
        if (asking) stay();
        else leave();
      }}
      onCancel={(event) => {
        event.preventDefault();
        leave();
      }}
    >
      <header>
        <h2>{title}</h2>
        <button type="button" className="link" onClick={leave}>
          {t("common.close")}
        </button>
      </header>
      {asking && (
        <div className="alert" role="alert">
          <p>{t("common.discardAsk")}</p>
          <div className="actions">
            <button type="button" ref={keep} onClick={stay}>
              {t("common.keepEditing")}
            </button>
            <button type="button" className="danger" onClick={onClose}>
              {t("common.discard")}
            </button>
          </div>
        </div>
      )}
      {children}
    </dialog>
  );
}

export function Confirm({
  title,
  body,
  action,
  tone = "danger",
  busy,
  error,
  onConfirm,
  onClose,
}: {
  title: string;
  body: string;
  action: string;
  tone?: "danger" | "primary";
  busy: boolean;
  error: unknown;
  onConfirm: () => void;
  onClose: () => void;
}) {
  const { t } = useTranslation();
  return (
    <Dialog title={title} onClose={onClose}>
      <p>{body}</p>
      {error ? (
        <p className="alert" role="alert">
          {errorText(t, error)}
        </p>
      ) : null}
      <div className="actions">
        <button type="button" className={tone} disabled={busy} onClick={onConfirm}>
          {busy ? t("common.saving") : action}
        </button>
        <button type="button" data-autofocus onClick={onClose}>
          {t("common.cancel")}
        </button>
      </div>
    </Dialog>
  );
}

export function RequestStatus({
  request,
}: {
  request: Pick<Schemas["RequestSummary"], "status" | "waiting_for" | "expected_on">;
}) {
  const { t } = useTranslation();
  return (
    <span className={`chip status-${request.status}`}>
      {request.status === "waiting" && request.waiting_for
        ? t(`waitingFor.${request.waiting_for}`)
        : t(`requestStatus.${request.status}`)}
    </span>
  );
}

export function Flags({ flags, explain }: { flags: Schemas["RegisterRow"]["flags"]; explain?: boolean }) {
  const { t } = useTranslation();
  if (flags.length === 0) return null;
  return (
    <ul className={explain ? "flags explained" : "flags"}>
      {flags.map((flag) => (
        <li key={flag}>
          <span className="chip flag">{t(`flags.${flag}.name`)}</span>
          {explain && <span>{t(`flags.${flag}.why`)}</span>}
        </li>
      ))}
    </ul>
  );
}
