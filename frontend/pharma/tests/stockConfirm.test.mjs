import { test } from 'node:test';
import assert from 'node:assert/strict';
import { confirmLocked } from '../src/js/app/stockConfirm.js';
import { STRINGS } from '../src/js/strings.js';

const now = new Date('2026-12-23T12:00:00Z');
const daysAgo = (n) => new Date(now.getTime() - n * 86400000).toISOString();

test('"Stock is correct" locks once checked stock is more than 7 days old', () => {
  assert.equal(confirmLocked(daysAgo(9), now), true);
  assert.equal(confirmLocked(daysAgo(5), now), false);
});

test('never-checked stock can still be confirmed the first time', () => {
  assert.equal(confirmLocked(null, now), false);
});

test('the locked hint exists in EN and HI', () => {
  assert.ok(STRINGS.en['home.confirmLockedHint'] && STRINGS.hi['home.confirmLockedHint']);
});
