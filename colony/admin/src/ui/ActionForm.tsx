import type { FormEventHandler, ReactNode } from "react";
import { useTranslation } from "react-i18next";

import { errorText } from "./errors";
import { FormError, SubmitButton } from "./form";

/** A form with the server's answer and one submit button. */
export function ActionForm({
  onSubmit,
  action,
  submit,
  busyText,
  danger,
  children,
}: {
  onSubmit: FormEventHandler<HTMLFormElement>;
  action: { isPending: boolean; error: unknown };
  submit: string;
  busyText?: string;
  danger?: boolean;
  children: ReactNode;
}) {
  const { t } = useTranslation();
  return (
    <form onSubmit={onSubmit} noValidate>
      {children}
      <FormError message={action.error ? errorText(t, action.error) : null} />
      <SubmitButton busy={action.isPending} busyText={busyText} danger={danger}>
        {submit}
      </SubmitButton>
    </form>
  );
}
