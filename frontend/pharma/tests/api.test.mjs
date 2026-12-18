import test from 'node:test';
import assert from 'node:assert/strict';
import { ApiError, createApi } from '../src/js/app/api.js';

function jsonResponse(status, body) {
  return {
    ok: status >= 200 && status < 300,
    status,
    headers: new Headers({ 'content-type': 'application/json' }),
    json: async () => body,
    text: async () => JSON.stringify(body),
    blob: async () => new Blob([JSON.stringify(body)], { type: 'application/json' }),
  };
}

test('api retries once after refreshing the token', async () => {
  const tokenCalls = [];
  let attempt = 0;
  let signedOutCalled = false;

  const api = createApi({
    getToken: async (force = false) => {
      tokenCalls.push(force);
      return force ? 'fresh-token' : 'stale-token';
    },
    fetchImpl: async (url, init) => {
      attempt += 1;
      if (attempt === 1) {
        assert.equal(init.headers.Authorization, 'Bearer stale-token');
        return jsonResponse(401, { error: { code: 'token_expired', message: 'Expired', details: {} } });
      }
      assert.equal(init.headers.Authorization, 'Bearer fresh-token');
      return jsonResponse(200, { ok: true, url });
    },
    onSignedOut: () => {
      signedOutCalled = true;
    },
  });

  const data = await api.get('/api/premises/1');
  assert.deepEqual(data, { ok: true, url: '/api/premises/1' });
  assert.deepEqual(tokenCalls, [false, true]);
  assert.equal(attempt, 2);
  assert.equal(signedOutCalled, false);
});

test('api calls onSignedOut and throws ApiError(401) on double 401', async () => {
  let signedOutLocation = null;
  const api = createApi({
    getToken: async (force = false) => (force ? 'still-bad' : 'bad'),
    fetchImpl: async () =>
      jsonResponse(401, { error: { code: 'authentication_required', message: 'Unauthorized', details: {} } }),
    onSignedOut: (loc) => {
      signedOutLocation = loc;
    },
    getLocation: () => '/app/stock',
  });

  await assert.rejects(
    () => api.get('/api/premises/1/medicines'),
    (err) => err instanceof ApiError && err.status === 401 && err.code === 'authentication_required'
  );
  assert.equal(signedOutLocation, '/app/stock');
});

test('api maps network errors to ApiError with status 0', async () => {
  const api = createApi({
    getToken: async () => 'tok',
    fetchImpl: async () => {
      throw new TypeError('Failed to fetch');
    },
    onSignedOut: () => {},
  });

  await assert.rejects(
    () => api.get('/api/premises/1'),
    (err) => err instanceof ApiError && err.status === 0
  );
});
