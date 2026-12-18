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
