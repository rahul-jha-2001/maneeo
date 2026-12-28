import { cloneElement, useId, type ReactElement, type ReactNode } from "react";
import { useTranslation } from "react-i18next";

type ControlProps = { id?: string; "aria-invalid"?: boolean; "aria-describedby"?: string };

export function Field({
  label,
  hint,
  error,
  children,
}: {
  label: string;
  hint?: ReactNode;
  /** A translation key, with the two ends of a range after "|" if it names them. */
  error?: string;
  children: ReactElement<ControlProps>;
}) {
  const { t } = useTranslation();
  const id = useId();
  const noteId = `${id}-note`;
  const [key = "", min, max] = error?.split("|") ?? [];
  return (
    <div className="field">
      <label htmlFor={id}>{label}</label>
      {cloneElement(children, {
        id,
        "aria-invalid": error ? true : undefined,
        "aria-describedby": error || hint ? noteId : undefined,
      })}
      {error ? (
        <span id={noteId} className="field-error">
          {t(key, { min, max })}
        </span>
      ) : hint ? (
        <span id={noteId} className="hint">
          {hint}
        </span>
      ) : null}
    </div>
  );
}

export function Check({
  label,
  ...props
}: { label: string } & React.InputHTMLAttributes<HTMLInputElement>) {
  return (
    <label className="check">
      <input type="checkbox" {...props} />
      <span>{label}</span>
    </label>
  );
}

export function FormError({ message }: { message: string | null }) {
  return message ? (
    <p className="alert" role="alert">
      {message}
    </p>
  ) : null;
}

export function SubmitButton({
  busy,
  busyText,
  danger,
  children,
}: {
  busy: boolean;
  /** Shown while busy, when that is not saving. */
  busyText?: string;
  /** For ending, cancelling and taking away. */
  danger?: boolean;
  children: ReactNode;
}) {
  const { t } = useTranslation();
  return (
    <button type="submit" className={danger ? "danger" : "primary"} disabled={busy}>
      {busy ? (busyText ?? t("common.saving")) : children}
    </button>
  );
}
