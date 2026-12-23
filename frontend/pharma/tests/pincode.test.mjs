import test from 'node:test';
import assert from 'node:assert/strict';
import { limitToSixDigits, pincodeValue, sixDigitPincode } from '../src/js/app/pincode.js';

test('sixDigitPincode keeps ASCII digits only and stops at six', () => {
  assert.equal(sixDigitPincode('22a6-0 0b1'), '226001');
  assert.equal(sixDigitPincode('226 001'), '226001');
  assert.equal(sixDigitPincode('22600199'), '226001');
  assert.equal(sixDigitPincode(''), '');
  assert.equal(sixDigitPincode(null), '');
});

test('pincodeValue accepts 6 digits starting 1-9, blank as null, and rejects the rest', () => {
  assert.deepEqual(pincodeValue('226001'), { ok: true, value: '226001' });
  assert.deepEqual(pincodeValue('  226001  '), { ok: true, value: '226001' });
  assert.deepEqual(pincodeValue(''), { ok: true, value: null });
  assert.deepEqual(pincodeValue('   '), { ok: true, value: null });
  assert.deepEqual(pincodeValue(null), { ok: true, value: null });
  assert.deepEqual(pincodeValue('026001'), { ok: false });
  assert.deepEqual(pincodeValue('22600'), { ok: false });
  assert.deepEqual(pincodeValue('2260011'), { ok: false });
  assert.deepEqual(pincodeValue('abc123'), { ok: false });
  assert.deepEqual(pincodeValue('226 001'), { ok: false });
});

test('limitToSixDigits cleans the input on every input event', () => {
  const listeners = {};
  const input = { value: '', addEventListener: (type, fn) => { listeners[type] = fn; } };
  limitToSixDigits(input);
  input.value = '226 001';
  listeners.input();
  assert.equal(input.value, '226001');
  input.value = '22-60-01-9';
  listeners.input();
  assert.equal(input.value, '226001');
});
