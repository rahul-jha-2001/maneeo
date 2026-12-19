// Write the default language's text into the pharma site's HTML.
//
// The pages translate themselves in the browser, but the text in the HTML is
// what shows before the script runs, and what search engines and link
// previews read. It must be the default language (Hindi), or the page opens in
// English and then flips. Run this after changing strings.js:
//
//   node frontend/scripts/render_pharma_html.mjs          rewrite the HTML
//   node frontend/scripts/render_pharma_html.mjs --check  exit 1 if it is stale
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { STRINGS } from '../pharma/src/js/strings.js';
import { DEFAULT_LANG } from '../pharma/src/js/i18n.js';

const PAGES = ['index.html', 'app/index.html', 'p/index.html', '404.html'].map((name) =>
  fileURLToPath(new URL(`../pharma/src/${name}`, import.meta.url))
);

const table = STRINGS[DEFAULT_LANG];

function lookup(key, page) {
  const text = table[key];
  if (text === undefined) throw new Error(`${page}: no ${DEFAULT_LANG} string for "${key}"`);
  return text;
}

function escapeText(text) {
  return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function escapeAttr(text) {
  return escapeText(text).replace(/"/g, '&quot;');
}

export function render(html, page = 'page') {
  let out = html.replace(/<html lang="[a-z]+"/, `<html lang="${DEFAULT_LANG}"`);

  // <tag ... data-i18n="key" ...>text</tag>, where text has no child elements.
  out = out.replace(
    /(<([a-z0-9]+)\b[^>]*\bdata-i18n="([^"]+)"[^>]*>)([^<]*)(<\/\2>)/g,
    (_m, open, _tag, key, _old, close) => `${open}${escapeText(lookup(key, page))}${close}`
  );
  const nested = out.match(/<([a-z0-9]+)\b[^>]*\bdata-i18n="([^"]+)"[^>]*>[^<]*<(?!\/\1>)/);
  if (nested) throw new Error(`${page}: data-i18n="${nested[2]}" wraps other elements`);

  // data-i18n-attr="attr:key, attr:key"
  out = out.replace(/<[a-z0-9]+\b[^>]*\bdata-i18n-attr="([^"]+)"[^>]*>/g, (tag, spec) => {
    let next = tag;
    for (const pair of spec.split(',')) {
      const [attr, key] = pair.split(':').map((part) => part.trim());
      if (!attr || !key) continue;
      const value = escapeAttr(lookup(key, page));
      const attrRe = new RegExp(`\\s${attr}="[^"]*"`);
      if (!attrRe.test(next)) throw new Error(`${page}: data-i18n-attr names missing ${attr}`);
      next = next.replace(attrRe, ` ${attr}="${value}"`);
    }
    return next;
  });

  // The language buttons start with the default pressed.
  out = out.replace(/(<button\b[^>]*\bdata-lang-btn="([a-z]+)"[^>]*\baria-pressed=")(true|false)(")/g,
    (_m, start, code, _old, end) => `${start}${code === DEFAULT_LANG ? 'true' : 'false'}${end}`);
  return out;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const check = process.argv.includes('--check');
  let stale = 0;
  for (const page of PAGES) {
    const html = readFileSync(page, 'utf8');
    const next = render(html, page);
    if (next === html) continue;
    stale += 1;
    if (check) console.error(`stale: ${page}`);
    else writeFileSync(page, next);
  }
  if (check && stale) {
    console.error('Run: node frontend/scripts/render_pharma_html.mjs');
    process.exit(1);
  }
  console.log(check ? 'pharma HTML is up to date' : `updated ${stale} page(s)`);
}
