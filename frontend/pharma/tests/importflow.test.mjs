import test from 'node:test';
import assert from 'node:assert/strict';
import { importActions, parseRupeesToPaise, sampleCells } from '../src/js/app/importflow.js';

// Fixture shapes match pharma/backend/src/imports/router.py
// (ImportPreviewResponse & ImportJobResponse)

test('importActions blocks confirm when job has row errors', () => {
  const job = {
    id: '11111111-1111-1111-1111-111111111111',
    mode: 'full_replace',
    status: 'previewed',
    row_count: 10,
    error_count: 2,
    errors: [
      { row: 3, column: 'quantity', message: 'Must be a non-negative integer' },
      { row: 7, column: 'brand_name', message: 'Required' },
    ],
    mapping: { brand_name: 0, quantity: 1 },
    duplicate_of_job_id: null,
    unlisted_count: 5,
  };
  const res = importActions(job);
  assert.equal(res.canConfirm, false);
  assert.equal(res.needsSecondConfirm, false);
  assert.equal(res.reason, 'has_errors');
});

test('importActions requires second confirm for clean full_replace with unlisted items', () => {
  const job = {
    job_id: '22222222-2222-2222-2222-222222222222',
    mode: 'full_replace',
    status: 'previewed',
    row_count: 20,
    new_medicines: 2,
    updated_medicines: 18,
    error_count: 0,
    errors: [],
    mapping: { brand_name: 0, quantity: 1 },
    duplicate_of_job_id: null,
    unlisted_count: 3,
  };
  const res = importActions(job);
  assert.equal(res.canConfirm, true);
  assert.equal(res.needsSecondConfirm, true);
  assert.equal(res.reason, null);
});

test('importActions does not require second confirm for clean incremental merge', () => {
  const job = {
    job_id: '33333333-3333-3333-3333-333333333333',
    mode: 'incremental',
    status: 'previewed',
    row_count: 12,
    new_medicines: 4,
    updated_medicines: 8,
    error_count: 0,
    errors: [],
    mapping: { brand_name: 0, quantity: 1 },
    duplicate_of_job_id: null,
    unlisted_count: 0,
  };
  const res = importActions(job);
  assert.equal(res.canConfirm, true);
  assert.equal(res.needsSecondConfirm, false);
  assert.equal(res.reason, null);
});

test('importActions blocks already-applied jobs', () => {
  const job = {
    id: '44444444-4444-4444-4444-444444444444',
    mode: 'incremental',
    status: 'applied',
    row_count: 5,
    error_count: 0,
    errors: [],
    unlisted_count: 0,
  };
  const res = importActions(job);
  assert.equal(res.canConfirm, false);
  assert.equal(res.needsSecondConfirm, false);
  assert.equal(res.reason, 'already_applied');
});

test('parseRupeesToPaise parses integer and decimal strings without floats', () => {
  assert.equal(parseRupeesToPaise(''), null);
  assert.equal(parseRupeesToPaise('123'), 12300);
  assert.equal(parseRupeesToPaise('1,234.50'), 123450);
  assert.equal(parseRupeesToPaise('0.05'), 5);
  assert.equal(parseRupeesToPaise('42.5'), 4250);
  assert.equal(parseRupeesToPaise('19.99'), 1999);
});

test('sampleCells shows the parsed row as the server understood it', () => {
  assert.deepEqual(
    sampleCells({
      brand_name: 'Dolo 650',
      generic_name: 'Paracetamol',
      strength: null,
      dosage_form: 'Tablet',
      manufacturer: null,
      quantity: 20,
      mrp_paise: 3000,
    }),
    ['Dolo 650', '—', 'Tablet', '—', '20', '₹30.00']
  );
  assert.equal(sampleCells({ brand_name: 'X', quantity: 0, mrp_paise: null })[5], '—');
});
