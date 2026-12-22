import test from 'node:test';
import assert from 'node:assert/strict';
import { STRINGS } from '../src/js/strings.js';
import { authErrorCode, authErrorKey, authErrorKeys } from '../src/js/app/authErrors.js';

test('authErrorKey maps rate-limit and quota codes on all stages', () => {
  for (const stage of ['send', 'resend', 'verify']) {
    assert.equal(authErrorKey('auth/too-many-requests', stage), 'signin.tooManyRequests');
    assert.equal(authErrorKey('auth/quota-exceeded', stage), 'signin.tooManyRequests');
  }
});

test('authErrorKey maps invalid/missing phone codes to signin.invalidPhone', () => {
  for (const stage of ['send', 'resend', 'verify']) {
    assert.equal(authErrorKey('auth/invalid-phone-number', stage), 'signin.invalidPhone');
    assert.equal(authErrorKey('auth/missing-phone-number', stage), 'signin.invalidPhone');
  }
});

test('authErrorKey maps captcha and app-credential codes', () => {
  for (const stage of ['send', 'resend', 'verify']) {
    assert.equal(authErrorKey('auth/captcha-check-failed', stage), 'signin.captchaFailed');
    assert.equal(authErrorKey('auth/invalid-app-credential', stage), 'signin.captchaFailed');
    assert.equal(authErrorKey('auth/missing-app-credential', stage), 'signin.captchaFailed');
  }
});

test('authErrorKey maps network failure', () => {
  for (const stage of ['send', 'resend', 'verify']) {
    assert.equal(authErrorKey('auth/network-request-failed', stage), 'signin.noConnection');
  }
});

test('authErrorKey maps verify-only code errors', () => {
  assert.equal(authErrorKey('auth/invalid-verification-code', 'verify'), 'signin.wrongCode');
  assert.equal(authErrorKey('auth/code-expired', 'verify'), 'signin.codeExpired');
  // Outside verify stage, fall back to the send failure message.
  assert.equal(authErrorKey('auth/invalid-verification-code', 'send'), 'signin.sendFailed');
  assert.equal(authErrorKey('auth/code-expired', 'resend'), 'signin.sendFailed');
});

test('authErrorKey falls back to generic stage message for unknown codes', () => {
  assert.equal(authErrorKey('auth/internal-error', 'send'), 'signin.sendFailed');
  assert.equal(authErrorKey('auth/internal-error', 'resend'), 'signin.sendFailed');
  assert.equal(authErrorKey('auth/internal-error', 'verify'), 'signin.wrongCode');
  assert.equal(authErrorKey('unknown', 'send'), 'signin.sendFailed');
  assert.equal(authErrorKey(undefined, 'verify'), 'signin.wrongCode');
  assert.equal(authErrorKey(null, 'resend'), 'signin.sendFailed');
});

test('authErrorCode keeps valid Firebase auth codes and normalizes others to unknown', () => {
  assert.equal(authErrorCode({ code: 'auth/too-many-requests' }), 'auth/too-many-requests');
  assert.equal(authErrorCode({ code: 'auth/code-expired' }), 'auth/code-expired');
  assert.equal(authErrorCode(new Error('Auth not configured')), 'unknown');
  assert.equal(authErrorCode({ code: '+919876543210' }), 'unknown');
  assert.equal(authErrorCode({ code: '<script>' }), 'unknown');
  assert.equal(authErrorCode(null), 'unknown');
  assert.equal(authErrorCode(undefined), 'unknown');
});

test('every key returned by authErrorKey exists in both STRINGS.en and STRINGS.hi', () => {
  const keys = authErrorKeys();
  assert.ok(keys.length >= 6);
  for (const key of keys) {
    assert.equal(typeof STRINGS.en[key], 'string', `missing en key: ${key}`);
    assert.ok(STRINGS.en[key].length > 0, `empty en key: ${key}`);
    assert.equal(typeof STRINGS.hi[key], 'string', `missing hi key: ${key}`);
    assert.ok(STRINGS.hi[key].length > 0, `empty hi key: ${key}`);
  }
});
