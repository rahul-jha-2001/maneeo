import test from 'node:test';
import assert from 'node:assert/strict';
import { normalizeIndianPhone, tenDigitPhone } from '../src/js/app/phone.js';

test('tenDigitPhone keeps digits only and stops at ten', () => {
  assert.equal(tenDigitPhone('98765abc43'), '9876543');
  assert.equal(tenDigitPhone('98765 43210'), '9876543210');
  assert.equal(tenDigitPhone('98765432109'), '9876543210');
  assert.equal(tenDigitPhone(''), '');
});

test('tenDigitPhone drops a pasted +91 or leading 0', () => {
  assert.equal(tenDigitPhone('+91 98765 43210'), '9876543210');
  assert.equal(tenDigitPhone('919876543210'), '9876543210');
  assert.equal(tenDigitPhone('09876543210'), '9876543210');
});

test('tenDigitPhone keeps a typed number that starts with 91', () => {
  assert.equal(tenDigitPhone('9198765432'), '9198765432');
});

test('normalizeIndianPhone accepts ten digits starting 6-9 only', () => {
  assert.deepEqual(normalizeIndianPhone('9999999999'), { digits: '9999999999', e164: '+919999999999' });
  assert.equal(normalizeIndianPhone('5999999999'), null);
  assert.equal(normalizeIndianPhone('999999999'), null);
});
