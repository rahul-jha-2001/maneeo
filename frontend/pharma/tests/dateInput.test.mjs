import test from 'node:test';
import assert from 'node:assert/strict';
import { dateValue, isoToTyped, limitToTypedDate, typedDate } from '../src/js/app/dateInput.js';

test('typedDate adds the dashes as digits are typed', () => {
  assert.equal(typedDate(''), '');
  assert.equal(typedDate('0'), '0');
  assert.equal(typedDate('01'), '01');
  assert.equal(typedDate('010'), '01-0');
  assert.equal(typedDate('0104'), '01-04');
  assert.equal(typedDate('01042'), '01-04-2');
  assert.equal(typedDate('01042024'), '01-04-2024');
});

test('typedDate stops at eight digits and drops letters', () => {
  assert.equal(typedDate('010420245'), '01-04-2024');
  assert.equal(typedDate('01a04b2024'), '01-04-2024');
});

test('typedDate lets backspace remove a dash without getting stuck', () => {
  assert.equal(typedDate('01-'), '01');
  assert.equal(typedDate('01-04-'), '01-04');
});

test('typedDate accepts pasted dates with any separator and short parts', () => {
  assert.equal(typedDate('01/04/2024'), '01-04-2024');
  assert.equal(typedDate('01.04.2024'), '01-04-2024');
  assert.equal(typedDate('1/4/2024'), '01-04-2024');
  assert.equal(typedDate(' 1 - 4 - 2024 '), '01-04-2024');
});

test('typedDate keeps up with a slash typed key by key', () => {
  // Each step feeds the field's current value plus the next key, as the input listener sees it.
  let value = '';
  for (const key of '1/4/2024') value = typedDate(value + key);
  assert.equal(value, '01-04-2024');
  value = '';
  for (const key of '15.08.2025') value = typedDate(value + key);
  assert.equal(value, '15-08-2025');
});

test('dateValue turns a typed date into the API date', () => {
  assert.deepEqual(dateValue('01-04-2024'), { ok: true, value: '2024-04-01' });
  assert.deepEqual(dateValue('31-03-2029'), { ok: true, value: '2029-03-31' });
  assert.deepEqual(dateValue('1/4/2024'), { ok: true, value: '2024-04-01' });
  assert.deepEqual(dateValue('29-02-2028'), { ok: true, value: '2028-02-29' });
});

test('dateValue treats blank as no date', () => {
  assert.deepEqual(dateValue(''), { ok: true, value: null });
  assert.deepEqual(dateValue('   '), { ok: true, value: null });
});

test('dateValue refuses unfinished or impossible dates', () => {
  for (const bad of ['01-04', '01-04-24', '31-02-2025', '29-02-2025', '00-04-2024', '01-13-2024', '32-01-2024', '01-04-1800']) {
    assert.equal(dateValue(bad).ok, false, bad);
  }
});

test('isoToTyped shows a saved date as DD-MM-YYYY', () => {
  assert.equal(isoToTyped('2024-04-01'), '01-04-2024');
  assert.equal(isoToTyped(null), '');
  assert.equal(isoToTyped(''), '');
  assert.equal(isoToTyped('garbage'), '');
});

test('limitToTypedDate formats the input as it changes', () => {
  const listeners = {};
  const input = { value: '', addEventListener: (name, fn) => { listeners[name] = fn; } };
  limitToTypedDate(input);
  input.value = '01042024';
  listeners.input();
  assert.equal(input.value, '01-04-2024');
});
