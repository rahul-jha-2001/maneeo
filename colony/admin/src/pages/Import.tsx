import { useState } from "react";
import { useTranslation } from "react-i18next";

import { api, call, fileBody } from "../api/client";
import { saveBlob } from "../api/files";
import type { Schemas } from "../api/types";
import { useSociety } from "../shell/society";
import { PageHead, Table } from "../ui/components";
import { errorText } from "../ui/errors";
import { Field, FormError } from "../ui/form";
import { useAction } from "../ui/hooks";

export function Import() {
  const { t } = useTranslation();
  const { society } = useSociety();
  const params = { path: { society_id: society.id } };
  const [file, setFile] = useState<File | null>(null);
  const template = useAction(async () => {
    const blob = await call(
      api.GET("/api/societies/{society_id}/imports/template", { params, parseAs: "blob" }),
    );
    saveBlob(blob as Blob, "flats-template.xlsx");
  });
  const preview = useAction((sheet: File) =>
    call(
      api.POST("/api/societies/{society_id}/imports/preview", { params, ...fileBody(sheet) }),
    ),
  );
  const confirm = useAction((sheet: File) =>
    call(
      api.POST("/api/societies/{society_id}/imports/confirm", { params, ...fileBody(sheet) }),
    ),
  );
  const error = template.error ?? preview.error ?? confirm.error;
  const result = preview.data;

  return (
    <>
      <PageHead title={t("nav.import")}>
        <button type="button" disabled={template.isPending} onClick={() => template.mutate(undefined)}>
          {t("import.template")}
        </button>
      </PageHead>
      <p>{t("import.intro")}</p>
      <form
        className="filters"
        onSubmit={(event) => {
          event.preventDefault();
          confirm.reset();
          if (file) preview.mutate(file);
        }}
      >
        <Field label={t("import.file")}>
          <input
            type="file"
            accept=".xlsx"
            onChange={(event) => {
              setFile(event.target.files?.[0] ?? null);
              preview.reset();
              confirm.reset();
            }}
          />
        </Field>
        <button type="submit" className="primary" disabled={!file || preview.isPending}>
          {t("import.upload")}
        </button>
      </form>
      <FormError message={error ? errorText(t, error) : null} />
      {confirm.data ? (
        <p className="notice" role="status">
          {t("import.done", {
            blocks: confirm.data.blocks_created,
            flats: confirm.data.flats_created,
            people: confirm.data.people_added,
          })}
        </p>
      ) : (
        result && (
          <Review
            preview={result}
            busy={confirm.isPending}
            onConfirm={() => file && confirm.mutate(file)}
          />
        )
      )}
    </>
  );
}

export function Review({
  preview,
  busy,
  onConfirm,
}: {
  preview: Schemas["ImportPreview"];
  busy: boolean;
  onConfirm: () => void;
}) {
  const { t } = useTranslation();
  const { problems, rows } = preview;
  return (
    <>
      {problems.length > 0 ? (
        <section className="panel">
          <p className="alert" role="alert">
            {t("import.problems", { count: problems.length })}
          </p>
          <Table>
            <thead>
              <tr role="row">
                <th role="columnheader">{t("import.row")}</th>
                <th role="columnheader">{t("import.column")}</th>
                <th role="columnheader">{t("import.problem")}</th>
              </tr>
            </thead>
            <tbody>
              {problems.map((problem, i) => (
                <tr role="row" key={i}>
                  <td role="cell" data-label={t("import.row")}>{problem.row}</td>
                  <td role="cell" data-label={t("import.column")}>{problem.column}</td>
                  <td role="cell" data-label={t("import.problem")}>{problem.message}</td>
                </tr>
              ))}
            </tbody>
          </Table>
        </section>
      ) : (
        <p className="notice" role="status">
          {t("import.ready", {
            blocks: preview.new_blocks,
            flats: preview.new_flats,
            people: preview.new_people,
          })}
        </p>
      )}
      <button
        type="button"
        className="primary"
        disabled={busy || problems.length > 0 || rows.length === 0}
        onClick={onConfirm}
      >
        {t("import.confirm")}
      </button>
      {rows.length > 0 && (
        <section className="panel">
          <h2>{t("import.preview")}</h2>
          <Table>
            <thead>
              <tr role="row">
                <th role="columnheader">{t("import.row")}</th>
                <th role="columnheader">{t("common.flat")}</th>
                <th role="columnheader">{t("import.owner")}</th>
                <th role="columnheader">{t("import.tenant")}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((row) => (
                <tr role="row" key={row.row}>
                  <td role="cell" data-label={t("import.row")}>{row.row}</td>
                  <td role="cell" data-label={t("common.flat")}>
                    {row.block ? `${row.block}-${row.flat}` : row.flat}
                  </td>
                  <td role="cell" data-label={t("import.owner")}>
                    {row.owner_name} {row.owner_phone}
                  </td>
                  <td role="cell" data-label={t("import.tenant")}>
                    {row.tenant_name} {row.tenant_phone}
                  </td>
                </tr>
              ))}
            </tbody>
          </Table>
        </section>
      )}
    </>
  );
}
