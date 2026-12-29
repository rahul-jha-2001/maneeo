export class ApiError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
    readonly details: Record<string, unknown> = {},
  ) {
    super(message);
  }
}

/** The server could not be reached, or did not answer in time. */
export class NetworkError extends Error {}

export type Request = {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE";
  query?: Record<string, string | number | boolean | string[] | null | undefined>;
  body?: unknown;
  form?: FormData;
};

export type Api = <T>(path: string, request?: Request) => Promise<T>;

type Options = {
  baseUrl: string;
  headers: () => Promise<Record<string, string>>;
  fetchImpl?: typeof fetch;
  timeoutMs?: number;
};

function queryString(query: Request["query"]): string {
  const parts: string[] = [];
  for (const [key, value] of Object.entries(query ?? {})) {
    if (value === undefined || value === null) continue;
    for (const item of Array.isArray(value) ? value : [value]) {
      parts.push(`${encodeURIComponent(key)}=${encodeURIComponent(String(item))}`);
    }
  }
  return parts.length ? `?${parts.join("&")}` : "";
}

let serverOffsetMs = 0;

/** Server clock minus phone clock from the last HTTP Date header, so countdowns stay accurate. */
export function getClockOffset(): number {
  return serverOffsetMs;
}

export function resetClockOffset(): void {
  serverOffsetMs = 0;
}

export function createApi({ baseUrl, headers, fetchImpl, timeoutMs = 20000 }: Options): Api {
  return async <T>(path: string, request: Request = {}): Promise<T> => {
    const { method = "GET", query, body, form } = request;
    const all = await headers();
    if (body !== undefined) all["Content-Type"] = "application/json";
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), form ? timeoutMs * 3 : timeoutMs);
    let status: number;
    let text: string;
    try {
      const response = await (fetchImpl ?? fetch)(`${baseUrl}${path}${queryString(query)}`, {
        method,
        headers: all,
        body: form ?? (body === undefined ? undefined : JSON.stringify(body)),
        signal: abort.signal,
      });
      const dateHeader = response.headers?.get?.("date");
      if (dateHeader) {
        const parsedDate = Date.parse(dateHeader);
        if (!Number.isNaN(parsedDate)) serverOffsetMs = parsedDate - Date.now();
      }
      status = response.status;
      text = await response.text();
    } catch {
      throw new NetworkError("network");
    } finally {
      clearTimeout(timer);
    }
    let parsed: unknown;
    try {
      parsed = text ? JSON.parse(text) : undefined;
    } catch {
      // A captive portal or proxy page, not our server.
      throw new NetworkError("not_json");
    }
    if (status >= 200 && status < 300) return parsed as T;
    const error = (parsed as { error?: Partial<ApiError> } | undefined)?.error;
    throw new ApiError(status, error?.code ?? "unknown", error?.message ?? "", error?.details ?? {});
  };
}
