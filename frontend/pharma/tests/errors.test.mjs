import test from 'node:test';
import assert from 'node:assert/strict';
import { errorMessage } from '../src/js/errors.js';

test('errorMessage maps owner_only and premises_not_found', () => {
  assert.equal(
    errorMessage({ status: 403, code: 'owner_only' }, 'en'),
    'Only the shop owner can do this.'
  );
  assert.equal(
    errorMessage({ status: 404, code: 'premises_not_found' }, 'en'),
    'You do not have access to this shop.'
  );
});

test('errorMessage maps status 0, 413, 415 and fallback', () => {
  assert.equal(
    errorMessage({ status: 0 }, 'en'),
    'No internet. Check your connection and try again.'
  );
  assert.match(errorMessage({ status: 413 }, 'en'), /large|5\s*MB/i);
  assert.match(errorMessage({ status: 415 }, 'en'), /type|allowed/i);
  assert.ok(errorMessage({ status: 500, code: 'mystery_code' }, 'en').length > 0);
});
