import test from 'node:test';
import assert from 'node:assert/strict';
import { STRINGS } from '../src/js/strings.js';
import { t } from '../src/js/i18n.js';
import { UP_DISTRICTS } from '../src/js/districts.js';

test('STRINGS.en and STRINGS.hi have identical keys', () => {
  const enKeys = Object.keys(STRINGS.en).sort();
  const hiKeys = Object.keys(STRINGS.hi).sort();
  assert.ok(enKeys.length > 30, 'expected substantial strings table');
  assert.deepEqual(hiKeys, enKeys);
});

test('STRINGS obey copy rules (no banned compliance words)', () => {
  const banned = /\b(compliant|certified|approved|guaranteed)\b/i;
  for (const [key, val] of Object.entries(STRINGS.en)) {
    assert.equal(banned.test(val), false, `banned word found in en.${key}: ${val}`);
  }
});

test('t interpolates placeholders and falls back cleanly', () => {
  assert.equal(t('common.readyCount', { done: 3, total: 4 }, 'en'), 'Your page: 3 of 4 ready');
  assert.equal(t('missing.key.xyz', {}, 'en'), 'missing.key.xyz');
});

test('UP_DISTRICTS lists all 75 districts sorted by English name', () => {
  assert.equal(UP_DISTRICTS.length, 75);
  const names = UP_DISTRICTS.map((d) => d.en);
  const sorted = [...names].sort((a, b) => a.localeCompare(b, 'en'));
  assert.deepEqual(names, sorted);
  for (const d of UP_DISTRICTS) {
    assert.ok(d.en && d.hi, `district missing en/hi: ${JSON.stringify(d)}`);
  }
});

test('Hindi is the default language', async () => {
  const { DEFAULT_LANG, getLang } = await import('../src/js/i18n.js');
  assert.equal(DEFAULT_LANG, 'hi');
  // No saved choice (node has no localStorage): Hindi, whatever the phone says.
  assert.equal(getLang(), 'hi');
});

test('the pages ship with the default language text already in their HTML', async () => {
  const { readFileSync } = await import('node:fs');
  const { render } = await import('../../scripts/render_pharma_html.mjs');
  for (const page of ['index.html', 'app/index.html', 'p/index.html', '404.html']) {
    const html = readFileSync(new URL(`../src/${page}`, import.meta.url), 'utf8');
    assert.equal(render(html, page), html, `${page} is stale: run node frontend/scripts/render_pharma_html.mjs`);
    assert.match(html, /<html lang="hi"/);
  }
});

test('Hindi copy uses the agreed everyday words, not formal ones', () => {
  // Word list: docs/superpowers/specs/2026-12-24-pharma-hindi-copy-design.md
  const formal =
    /सत्यापित|प्रकाशित|परिसर|पूर्णांक|निष्क्रिय|प्राधिकरण|आमंत्रण|सहेज|कृपया|धारक|वैध|सहमति|सहमत|संख्या|नमूना|उदाहरण|दर्ज|लागू|इम्पोर्ट|दोबारा|अंकों|शुरुआती|झलक|मुख्य|ताकि|दाम/;
  for (const [key, val] of Object.entries(STRINGS.hi)) {
    assert.equal(formal.test(val), false, `formal word in hi.${key}: ${val}`);
  }
});

test('the counter sign carries the same Hindi line whatever the app language', () => {
  assert.equal(STRINGS.en['landing.signScanHi'], STRINGS.hi['landing.signScanHi']);
});
