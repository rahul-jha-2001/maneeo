import test from 'node:test';
import assert from 'node:assert/strict';
import { normalize, filterMedicines, paginate, debounce } from '../src/js/search.js';

test('paginate caps at 50', () => {
  const items = Array.from({ length: 120 }, (_, i) => ({ id: i, brand_name: `Med ${i}` }));
  const p0 = paginate(items, 0);
  assert.equal(p0.rows.length, 50);
  assert.equal(p0.hasMore, true);

  const p1 = paginate(items, 1);
  assert.equal(p1.rows.length, 50);
  assert.equal(p1.hasMore, true);

  const p2 = paginate(items, 2);
  assert.equal(p2.rows.length, 20);
  assert.equal(p2.hasMore, false);
});

test('filter is case- and diacritic-insensitive', () => {
  const items = [
    { brand_name: 'Paracetamol', strength: '500mg', dosage_form: 'Tablet', manufacturer: 'Cipla' },
    { brand_name: 'Crocin Advance', strength: '650mg', dosage_form: 'Tablet', manufacturer: 'Haleon' },
    { brand_name: 'Caféine Plus', strength: '50mg', dosage_form: 'Capsule', manufacturer: 'Sun Pharma' },
    { brand_name: 'Azithral', strength: '500mg', dosage_form: 'Tablet', manufacturer: 'Alembic Crocin Lab' },
  ];

  const r1 = filterMedicines(items, 'PARACET');
  assert.equal(r1.length, 1);
  assert.equal(r1[0].brand_name, 'Paracetamol');

  const r2 = filterMedicines(items, 'crocin');
  assert.equal(r2.length, 2);
  assert.deepEqual(
    r2.map((x) => x.brand_name),
    ['Crocin Advance', 'Azithral']
  );

  const r3 = filterMedicines(items, 'cafeine');
  assert.equal(r3.length, 1);
  assert.equal(r3[0].brand_name, 'Caféine Plus');
});

test('normalize strips diacritics and collapses whitespace', () => {
  assert.equal(normalize('  Crème   Brûlée  '), 'creme brulee');
});

test('debounce waits before invoking', async () => {
  let calls = 0;
  const fn = debounce(() => {
    calls += 1;
  }, 20);
  fn();
  fn();
  fn();
  assert.equal(calls, 0);
  await new Promise((r) => setTimeout(r, 45));
  assert.equal(calls, 1);
});
