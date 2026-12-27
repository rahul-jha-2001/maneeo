import type { UseInfiniteQueryResult, UseQueryResult } from "@tanstack/react-query";
import { useEffect, useRef, type ReactNode } from "react";
import { useTranslation } from "react-i18next";

import type { Schemas } from "../api/types";
import { errorText } from "./errors";

export function PageHead({ title, children }: { title: string; children?: ReactNode }) {
  return (
    <header className="page-head">
      <h1>{title}</h1>
      <div className="actions">{children}</div>
    </header>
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
      <button type="button" onClick={retry}>
        {t("common.retry")}
      </button>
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

export function Dialog({
  title,
  onClose,
  children,
}: {
  title: string;
  onClose: () => void;
  children: ReactNode;
}) {
  const { t } = useTranslation();
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const dialog = ref.current;
    if (dialog && !dialog.open) dialog.showModal();
    return () => dialog?.close();
  }, []);
  return (
    <dialog
      ref={ref}
      aria-label={title}
      onCancel={(event) => {
        event.preventDefault();
        onClose();
      }}
    >
      <header>
        <h2>{title}</h2>
        <button type="button" className="link" onClick={onClose}>
          {t("common.close")}
        </button>
      </header>
      {children}
    </dialog>
  );
}

export function Confirm({
  title,
  body,
  action,
  busy,
  error,
  onConfirm,
  onClose,
}: {
  title: string;
  body: string;
  action: string;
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
        <button type="button" className="danger" disabled={busy} onClick={onConfirm}>
          {action}
        </button>
        <button type="button" onClick={onClose}>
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
