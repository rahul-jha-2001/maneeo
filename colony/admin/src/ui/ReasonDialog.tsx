import { zodResolver } from "@hookform/resolvers/zod";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { ActionForm } from "./ActionForm";
import { Dialog } from "./components";
import { Field } from "./form";
import { useAction } from "./hooks";
import { required } from "./schema";

const schema = z.object({ reason: required.max(200) });

/** Cancelling something in the accounts always needs a reason, which stays on record. */
export function ReasonDialog({
  title,
  body,
  submit,
  said,
  onSubmit,
  onClose,
}: {
  title: string;
  body: string;
  submit: string;
  said: string;
  onSubmit: (reason: string) => Promise<unknown>;
  onClose: () => void;
}) {
  const { t } = useTranslation();
  const form = useForm({ resolver: zodResolver(schema), defaultValues: { reason: "" } });
  const save = useAction((values: z.infer<typeof schema>) => onSubmit(values.reason), onClose, said);
  return (
    <Dialog title={title} onClose={onClose}>
      <p>{body}</p>
      <ActionForm
        onSubmit={form.handleSubmit((values) => save.mutate(values))}
        action={save}
        submit={submit}
        danger
      >
        <Field label={t("money.reason")} error={form.formState.errors.reason?.message}>
          <input {...form.register("reason")} />
        </Field>
      </ActionForm>
    </Dialog>
  );
}
