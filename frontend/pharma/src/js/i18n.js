import { STRINGS } from './strings.js';

const STORAGE_KEY = 'maneeo-pharma-lang';
// The public store page keeps its own choice: an owner who reads the app in
// English must not make their customers' page (or their own view of it)
// open in English. Customers get Hindi unless they pick English there.
const STORE_PAGE_STORAGE_KEY = 'maneeo-pharma-store-lang';
export const DEFAULT_LANG = 'hi';
let storageKey = STORAGE_KEY;

/** Call once when the public store page starts, before reading the language. */
export function useStorePageLang() {
  storageKey = STORE_PAGE_STORAGE_KEY;
}
const listeners = new Set();

export function getLang() {
  try {
    if (typeof globalThis.localStorage !== 'undefined') {
      const saved = globalThis.localStorage.getItem(storageKey);
      if (saved === 'en' || saved === 'hi') {
        return saved;
      }
    }
  } catch {
    // Ignore storage access errors in restricted browsers
  }
  // Hindi unless the visitor picked English. The phone's language is not a
  // signal: nearly every Indian phone reports English.
  return DEFAULT_LANG;
}

export function t(key, vars = {}, lang = getLang()) {
  const table = STRINGS[lang] || STRINGS[DEFAULT_LANG];
  let text = table[key];
  if (text === undefined) {
    text = STRINGS.en[key];
  }
  if (text === undefined) {
    return key;
  }
  if (!vars) {
    return text;
  }
  return text.replace(/\{([a-zA-Z0-9_]+)\}/g, (match, name) => {
    if (Object.prototype.hasOwnProperty.call(vars, name) && vars[name] !== undefined && vars[name] !== null) {
      return String(vars[name]);
    }
    return match;
  });
}

export function applyTranslations(root = globalThis.document, lang = getLang()) {
  if (!root || typeof root.querySelectorAll !== 'function') {
    return;
  }
  for (const node of root.querySelectorAll('[data-i18n]')) {
    const key = node.getAttribute('data-i18n');
    if (key) {
      node.textContent = t(key, {}, lang);
    }
  }
  for (const node of root.querySelectorAll('[data-i18n-attr]')) {
    const spec = node.getAttribute('data-i18n-attr') || '';
    for (const pair of spec.split(',')) {
      const trimmed = pair.trim();
      if (!trimmed) continue;
      const idx = trimmed.indexOf(':');
      if (idx <= 0) continue;
      const attr = trimmed.slice(0, idx).trim();
      const key = trimmed.slice(idx + 1).trim();
      if (attr && key) {
        node.setAttribute(attr, t(key, {}, lang));
      }
    }
  }
  for (const btn of root.querySelectorAll('[data-lang-btn]')) {
    const value = btn.getAttribute('data-lang-btn');
    btn.setAttribute('aria-pressed', value === lang ? 'true' : 'false');
  }
}

export function setLang(lang) {
  const next = lang === 'en' ? 'en' : 'hi';
  try {
    if (typeof globalThis.localStorage !== 'undefined') {
      globalThis.localStorage.setItem(storageKey, next);
    }
  } catch {
    // Ignore storage errors
  }
  if (typeof globalThis.document !== 'undefined') {
    if (globalThis.document.documentElement) {
      globalThis.document.documentElement.lang = next;
    }
    applyTranslations(globalThis.document, next);
  }
  for (const cb of listeners) {
    try {
      cb(next);
    } catch {
      // Isolate listener errors
    }
  }
  return next;
}

export function onLangChange(cb) {
  listeners.add(cb);
  return () => listeners.delete(cb);
}
