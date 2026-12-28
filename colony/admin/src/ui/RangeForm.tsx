import { zodResolver } from "@hookform/resolvers/zod";
import { useForm } from "react-hook-form";
import { useTranslation } from "react-i18next";
import { z } from "zod";

import { errorText } from "./errors";
import { localDate } from "./format";
import { Field, FormError, SubmitButton } from "./form";
import { useAction } from "./hooks";

const schema = z
  .object({ start: z.iso.date("errors.badDate"), end: z.iso.date("errors.badDate") })
  .refine((v) => v.start <= v.end, { path: ["end"], message: "errors.badDate" });
export type Range = z.infer<typeof schema>;

export function RangeForm({
  submit,
  onSubmit,
}: {
  submit: string;
  onSubmit: (range: Range) => Promise<unknown>;
}) {
  const { t } = useTranslation();
  const form = useForm<Range>({
    resolver: zodResolver(schema),
    defaultValues: { start: `${localDate().slice(0, 7)}-01`, end: localDate() },
  });
  const action = useAction(onSubmit);
  const errors = form.formState.errors;
  return (
    <>
      <form className="filters" onSubmit={form.handleSubmit((v) => action.mutate(v))} noValidate>
        <Field label={t("common.from")} error={errors.start?.message}>
          <input type="date" {...form.register("start")} />
        </Field>
        <Field label={t("common.to")} error={errors.end?.message}>
          <input type="date" {...form.register("end")} />
        </Field>
        <SubmitButton busy={action.isPending} busyText={t("common.loading")}>
          {submit}
        </SubmitButton>
      </form>
      <FormError message={action.error ? errorText(t, action.error) : null} />
    </>
  );
}
