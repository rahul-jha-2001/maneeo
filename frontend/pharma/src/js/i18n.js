import { STRINGS } from './strings.js';

const STORAGE_KEY = 'maneeo-pharma-lang';
const listeners = new Set();

export function getLang() {
  try {
    if (typeof globalThis.localStorage !== 'undefined') {
      const saved = globalThis.localStorage.getItem(STORAGE_KEY);
      if (saved === 'en' || saved === 'hi') {
        return saved;
      }
    }
  } catch {
    // Ignore storage access errors in restricted browsers
  }
  if (typeof globalThis.navigator !== 'undefined' && typeof globalThis.navigator.language === 'string') {
    if (globalThis.navigator.language.toLowerCase().startsWith('hi')) {
      return 'hi';
    }
  }
  return 'en';
}

export function t(key, vars = {}, lang = getLang()) {
  const table = STRINGS[lang] || STRINGS.en;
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
  const next = lang === 'hi' ? 'hi' : 'en';
  try {
    if (typeof globalThis.localStorage !== 'undefined') {
      globalThis.localStorage.setItem(STORAGE_KEY, next);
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
