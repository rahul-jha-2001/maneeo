const FIREBASE_CODE_RE = /^auth\/[a-z0-9-]{1,64}$/;

const COMMON_CODE_TO_KEY = {
  'auth/too-many-requests': 'signin.tooManyRequests',
  'auth/quota-exceeded': 'signin.tooManyRequests',
  'auth/invalid-phone-number': 'signin.invalidPhone',
  'auth/missing-phone-number': 'signin.invalidPhone',
  'auth/captcha-check-failed': 'signin.captchaFailed',
  'auth/invalid-app-credential': 'signin.captchaFailed',
  'auth/missing-app-credential': 'signin.captchaFailed',
  'auth/network-request-failed': 'signin.noConnection',
};

const VERIFY_CODE_TO_KEY = {
  'auth/invalid-verification-code': 'signin.wrongCode',
  'auth/code-expired': 'signin.codeExpired',
};

const STAGE_FALLBACK_KEY = {
  send: 'signin.sendFailed',
  resend: 'signin.sendFailed',
  verify: 'signin.wrongCode',
};

/**
 * Extract a safe Firebase auth error code, or "unknown" when missing/unexpected.
 */
export function authErrorCode(err) {
  const code = err && typeof err.code === 'string' ? err.code : '';
  return FIREBASE_CODE_RE.test(code) ? code : 'unknown';
}

/**
 * Map a Firebase error code and sign-in stage ('send' | 'resend' | 'verify')
 * to a user-facing strings.js key.
 */
export function authErrorKey(code, stage) {
  if (typeof code === 'string') {
    if (Object.prototype.hasOwnProperty.call(COMMON_CODE_TO_KEY, code)) {
      return COMMON_CODE_TO_KEY[code];
    }
    if (stage === 'verify' && Object.prototype.hasOwnProperty.call(VERIFY_CODE_TO_KEY, code)) {
      return VERIFY_CODE_TO_KEY[code];
    }
  }
  return STAGE_FALLBACK_KEY[stage] || 'signin.sendFailed';
}

/**
 * Return every strings.js key that authErrorKey can return.
 */
export function authErrorKeys() {
  return [
    ...new Set([
      ...Object.values(COMMON_CODE_TO_KEY),
      ...Object.values(VERIFY_CODE_TO_KEY),
      ...Object.values(STAGE_FALLBACK_KEY),
    ]),
  ];
}
