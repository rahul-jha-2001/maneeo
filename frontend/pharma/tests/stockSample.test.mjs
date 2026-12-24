import test from 'node:test';
import assert from 'node:assert/strict';
import { sampleCsv, sampleTable } from '../src/js/app/stockSample.js';

test('the retail sample has the two required columns and no PTR/PTC', () => {
  const { headers, rows } = sampleTable('retail');
  assert.ok(headers.includes('Item Name'));
  assert.ok(headers.includes('Qty'));
  assert.ok(!headers.includes('PTR'));
  assert.ok(!headers.includes('PTC'));
  assert.ok(rows.length >= 3);
  for (const row of rows) assert.equal(row.length, headers.length);
});

test('the hospital sample adds PTR and PTC', () => {
  const { headers, rows } = sampleTable('hospital');
  assert.ok(headers.includes('PTR'));
  assert.ok(headers.includes('PTC'));
  for (const row of rows) assert.equal(row.length, headers.length);
});

test('sample rows use the formats the import accepts', () => {
  const { headers, rows } = sampleTable('hospital');
  const col = (name) => headers.indexOf(name);
  for (const row of rows) {
    assert.match(row[col('Qty')], /^\d+$/);
    for (const money of ['MRP', 'PTR', 'PTC']) assert.match(row[col(money)], /^\d+\.\d{2}$/);
    assert.match(row[col('Expiry')], /^(\d{2}\/\d{4}|[A-Z][a-z]{2}-\d{2})$/);
  }
});

test('required columns come first and hospital prices follow MRP', () => {
  assert.deepEqual(sampleTable('retail').headers.slice(0, 3), ['Item Name', 'Qty', 'MRP']);
  assert.deepEqual(sampleTable('hospital').headers.slice(0, 5), ['Item Name', 'Qty', 'MRP', 'PTR', 'PTC']);
});

test('sampleCsv is the table as plain CSV with one header line', () => {
  const csv = sampleCsv('retail');
  const lines = csv.trim().split('\n');
  const { headers, rows } = sampleTable('retail');
  assert.equal(lines[0], headers.join(','));
  assert.equal(lines.length, rows.length + 1);
  assert.ok(!csv.startsWith('\ufeff'), 'no byte-order mark: the import reads plain UTF-8 headers');
  assert.ok(/^[\x00-\x7f]*$/.test(csv), 'ASCII only, so any spreadsheet app opens it cleanly');
});
