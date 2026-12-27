import createClient from "openapi-fetch";

import type { paths } from "../../../shared/api";

export class ApiError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
    readonly details: Record<string, unknown> = {},
  ) {
    super(message);
    this.name = "ApiError";
  }
}

let getToken: () => Promise<string | null> = () => Promise.resolve(null);
let onUnauthorized: () => void = () => {};

export function configureApi(options: {
  getToken: () => Promise<string | null>;
  onUnauthorized: () => void;
}) {
  getToken = options.getToken;
  onUnauthorized = options.onUnauthorized;
}

export const api = createClient<paths>({
  baseUrl: globalThis.location?.origin ?? "",
  fetch: (request) => globalThis.fetch(request),
});

api.use({
  async onRequest({ request }) {
    const token = await getToken();
    if (token) request.headers.set("Authorization", `Bearer ${token}`);
    return request;
  },
});

function toError(status: number, body: unknown): ApiError {
  const error = (body as { error?: { code?: string; message?: string; details?: object } } | null)
    ?.error;
  return new ApiError(
    status,
    error?.code ?? "server_error",
    error?.message ?? "",
    (error?.details ?? {}) as Record<string, unknown>,
  );
}

/** Turns an openapi-fetch result into data or a thrown ApiError. */
export async function call<T>(
  request: Promise<{ data?: T; error?: unknown; response: Response }>,
): Promise<T> {
  let result;
  try {
    result = await request;
  } catch (cause) {
    if (cause instanceof ApiError) throw cause;
    throw new ApiError(0, "offline", "");
  }
  if (!result.response.ok) {
    if (result.response.status === 401) onUnauthorized();
    throw toError(result.response.status, result.error);
  }
  return result.data as T;
}

/** openapi-typescript types uploads as a string; this sends the real multipart body. */
export function fileBody(file: File) {
  return {
    body: { file: file as unknown as string },
    bodySerializer: () => {
      const form = new FormData();
      form.append("file", file);
      return form;
    },
  };
}
