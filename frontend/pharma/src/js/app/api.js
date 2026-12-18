export class ApiError extends Error {
  constructor(status, code, message, details = {}) {
    super(message || code || `HTTP ${status}`);
    this.name = 'ApiError';
    this.status = status;
    this.code = code || `http_${status}`;
    this.details = details || {};
  }
}

async function parseError(res) {
  let code = `http_${res.status}`;
  let message = res.statusText || `HTTP ${res.status}`;
  let details = {};
  try {
    const ct = res.headers.get('content-type') || '';
    if (ct.includes('application/json')) {
      const data = await res.json();
      if (data && data.error && typeof data.error === 'object') {
        code = data.error.code || code;
        message = data.error.message || message;
        details = data.error.details || {};
      }
    }
  } catch {
    // Ignore unparseable error bodies
  }
  return new ApiError(res.status, code, message, details);
}

/**
 * Authenticated API client with single-retry token refresh on 401.
 */
export function createApi({
  getToken,
  fetchImpl = globalThis.fetch.bind(globalThis),
  onSignedOut = () => {},
  getLocation = () => (typeof globalThis.location !== 'undefined' ? globalThis.location.pathname + globalThis.location.search : '/app/'),
}) {
  async function sendOnce(method, path, { body, headers = {}, isForm = false }, forceRefresh) {
    const token = await getToken(forceRefresh);
    const reqHeaders = { ...headers };
    if (token) {
      reqHeaders.Authorization = `Bearer ${token}`;
    }
    let payload = body;
    if (body !== undefined && body !== null && !isForm) {
      reqHeaders['Content-Type'] = 'application/json';
      payload = JSON.stringify(body);
    }
    let res;
    try {
      res = await fetchImpl(path, {
        method,
        headers: reqHeaders,
        body: method === 'GET' || method === 'HEAD' ? undefined : payload,
      });
    } catch (err) {
      throw new ApiError(0, 'network_error', err?.message || 'Network error', {});
    }
    return res;
  }

  async function request(method, path, opts = {}) {
    let res = await sendOnce(method, path, opts, false);
    if (res.status === 401) {
      res = await sendOnce(method, path, opts, true);
      if (res.status === 401) {
        const err = await parseError(res);
        onSignedOut(getLocation());
        throw err;
      }
    }
    if (!res.ok) {
      throw await parseError(res);
    }
    if (res.status === 204 || opts.responseType === 'none') {
      return null;
    }
    if (opts.responseType === 'blob') {
      return res.blob();
    }
    if (opts.responseType === 'text') {
      return res.text();
    }
    const ct = res.headers.get('content-type') || '';
    if (ct.includes('application/json')) {
      return res.json();
    }
    return res.text();
  }

  return {
    get: (path, opts = {}) => request('GET', path, opts),
    post: (path, body, opts = {}) => request('POST', path, { ...opts, body }),
    patch: (path, body, opts = {}) => request('PATCH', path, { ...opts, body }),
    del: (path, opts = {}) => request('DELETE', path, opts),
    upload: (path, formData, opts = {}) =>
      request('POST', path, { ...opts, body: formData, isForm: true }),
    blob: (path, opts = {}) => request('GET', path, { ...opts, responseType: 'blob' }),
    async download(path, filename) {
      const blob = await request('GET', path, { responseType: 'blob' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = filename;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 5000);
    },
  };
}
