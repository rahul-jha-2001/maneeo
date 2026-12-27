import { api, call, fileBody } from "./client";

export async function uploadPhotos(
  societyId: string,
  files: FileList | null | undefined,
  purpose: "request" | "notice" | "expense" | "daily_help" = "request",
) {
  const ids: string[] = [];
  for (const file of Array.from(files ?? []).slice(0, 5)) {
    const photo = await call(
      api.POST("/api/societies/{society_id}/files", {
        params: { path: { society_id: societyId }, query: { purpose } },
        ...fileBody(file),
      }),
    );
    ids.push(photo.id);
  }
  return ids;
}

export function saveBlob(blob: Blob, name: string) {
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 1000);
}
