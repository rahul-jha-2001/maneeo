import { initializeApp, getApps } from '../../vendor/firebase-12.19.0/firebase-app.js';
import {
  RecaptchaVerifier,
  connectAuthEmulator,
  getAuth,
  onAuthStateChanged,
  signInWithPhoneNumber,
  signOut as fbSignOut,
} from '../../vendor/firebase-12.19.0/firebase-auth.js';

let authInstance = null;
let configured = false;
let emulatorMode = false;
let recaptchaVerifier = null;
let initialized = false;
let currentUser = null;
const userListeners = new Set();

export function readFirebaseConfig() {
  const node = document.getElementById('firebase-config');
  if (!node) return {};
  try {
    return JSON.parse(node.textContent || '{}');
  } catch {
    return {};
  }
}

export function isAuthConfigured() {
  return configured;
}

export function isEmulatorMode() {
  return emulatorMode;
}

export function getCurrentUser() {
  return currentUser;
}

export async function initAuth(explicitConfig) {
  if (initialized) return;
  initialized = true;
  const config = explicitConfig || readFirebaseConfig();

  if (!config || (!config.apiKey && !config.emulator)) {
    configured = false;
    return;
  }

  configured = true;
  emulatorMode = Boolean(config.emulator);

  const firebaseConfig = emulatorMode
    ? {
        apiKey: config.apiKey || 'demo-key',
        projectId: config.projectId || 'demo-maneeo-pharma',
        authDomain: `${config.projectId || 'demo-maneeo-pharma'}.firebaseapp.com`,
      }
    : {
        apiKey: config.apiKey,
        authDomain: config.authDomain,
        projectId: config.projectId,
        appId: config.appId,
      };

  const app = getApps().length ? getApps()[0] : initializeApp(firebaseConfig);
  authInstance = getAuth(app);

  if (emulatorMode) {
    authInstance.settings.appVerificationDisabledForTesting = true;
    connectAuthEmulator(authInstance, config.emulator, { disableWarnings: true });
  }

  await new Promise((resolve) => {
    let first = true;
    onAuthStateChanged(authInstance, (user) => {
      currentUser = user || null;
      for (const cb of userListeners) {
        try {
          cb(currentUser);
        } catch {
          // Isolate listener errors
        }
      }
      if (first) {
        first = false;
        resolve();
      }
    });
  });
}

export function onUser(cb) {
  userListeners.add(cb);
  return () => userListeners.delete(cb);
}

export function clearRecaptcha() {
  if (recaptchaVerifier) {
    try {
      recaptchaVerifier.clear();
    } catch {
      // Ignore cleanup errors
    }
    recaptchaVerifier = null;
  }
}

export async function sendCode(phoneE164, buttonEl) {
  if (!authInstance) {
    throw new Error('Auth not configured');
  }
  clearRecaptcha();
  recaptchaVerifier = new RecaptchaVerifier(authInstance, buttonEl, {
    size: 'invisible',
  });
  return signInWithPhoneNumber(authInstance, phoneE164, recaptchaVerifier);
}

export async function confirmCode(confirmation, code) {
  return confirmation.confirm(code);
}

export async function getIdToken(force = false) {
  const user = authInstance?.currentUser || currentUser;
  if (!user) return null;
  return user.getIdToken(force);
}

export async function signOut() {
  clearRecaptcha();
  if (authInstance) {
    await fbSignOut(authInstance);
  }
  currentUser = null;
}
