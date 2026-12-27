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
  hint?: string;
  error?: string;
  children: ReactElement<ControlProps>;
}) {
  const { t } = useTranslation();
  const id = useId();
  const noteId = `${id}-note`;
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
          {t(error)}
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

export function SubmitButton({ busy, children }: { busy: boolean; children: ReactNode }) {
  return (
    <button type="submit" className="primary" disabled={busy}>
      {children}
    </button>
  );
}
