import { test } from 'node:test';
import assert from 'node:assert/strict';

// A tiny in-memory localStorage, shared by the owner app and the store page
// the way one browser shares it.
const saved = new Map();
globalThis.localStorage = {
  getItem: (k) => (saved.has(k) ? saved.get(k) : null),
  setItem: (k, v) => saved.set(k, String(v)),
  removeItem: (k) => saved.delete(k),
};

const i18n = await import('../src/js/i18n.js');

test('the store page opens in Hindi even when the owner app is set to English', () => {
  i18n.setLang('en'); // the owner picks English in the app
  assert.equal(i18n.getLang(), 'en');

  i18n.useStorePageLang(); // what the store page does when it starts
  assert.equal(i18n.getLang(), 'hi');
});

test("a visitor's English choice on the store page is remembered for the store page only", () => {
  i18n.useStorePageLang();
  saved.set('maneeo-pharma-lang', 'hi'); // owner app back on Hindi
  i18n.setLang('en'); // visitor taps EN on the store page
  assert.equal(i18n.getLang(), 'en');
  assert.equal(saved.get('maneeo-pharma-lang'), 'hi', 'owner app setting untouched');
});
