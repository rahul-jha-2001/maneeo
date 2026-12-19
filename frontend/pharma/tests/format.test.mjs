import test from 'node:test';
import assert from 'node:assert/strict';
import { formatPaise, formatQty, formatDate, daysSince, isStale } from '../src/js/format.js';

test('formatPaise formats Indian rupee grouping from integer paise', () => {
  assert.equal(formatPaise(123450), '₹1,234.50');
  assert.equal(formatPaise(10000000), '₹1,00,000.00');
  assert.equal(formatPaise(5), '₹0.05');
  assert.equal(formatPaise(0), '₹0.00');
  assert.equal(formatPaise(null), '—');
  assert.equal(formatPaise(undefined), '—');
});

test('formatQty preserves 0 and renders null/undefined as em dash', () => {
  assert.equal(formatQty(0), '0');
  assert.equal(formatQty(42), '42');
  assert.equal(formatQty(null), '—');
  assert.equal(formatQty(undefined), '—');
});

test('isStale and daysSince flag stock older than 7 days or missing', () => {
  assert.equal(
    isStale('2026-12-10T00:00:00Z', new Date('2026-12-18T00:00:01Z')),
    true
  );
  assert.equal(
    isStale('2026-12-12T00:00:00Z', new Date('2026-12-18T00:00:00Z')),
    false
  );
  assert.equal(isStale(null, new Date('2026-12-18T00:00:00Z')), true);
  assert.equal(
    daysSince('2026-12-10T00:00:00Z', new Date('2026-12-18T00:00:01Z')),
    8
  );
  assert.equal(daysSince(null), null);
});

test('formatDate formats English and Hindi dates', () => {
  const en = formatDate('2026-12-18T10:00:00Z', 'en');
  assert.match(en, /18/);
  assert.match(en, /2026/);
  const hi = formatDate('2026-12-18T10:00:00Z', 'hi');
  assert.match(hi, /18/);
  assert.match(hi, /2026/);
  assert.match(hi, /दिसंबर/);
  assert.equal(formatDate(null, 'en'), '—');
});
