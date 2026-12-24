import test from 'node:test';
import assert from 'node:assert/strict';
import { STATES, UP_DISTRICTS, districtsForState } from '../src/js/districts.js';

test('STATES contains all 28 states and 8 union territories with unique codes', () => {
  assert.equal(STATES.length, 36);
  const codes = STATES.map((s) => s.code);
  assert.equal(new Set(codes).size, 36);
  for (const s of STATES) {
    assert.match(s.code, /^IN-[A-Z]{2}$/, `invalid state code: ${s.code}`);
    assert.ok(s.en && s.en.trim(), `state missing en name: ${JSON.stringify(s)}`);
    assert.ok(s.hi && s.hi.trim(), `state missing hi name: ${JSON.stringify(s)}`);
  }
});

test('only Uttar Pradesh (IN-UP) is enabled and has 75 districts', () => {
  const enabled = STATES.filter((s) => Array.isArray(s.districts) && s.districts.length > 0);
  assert.equal(enabled.length, 1);
  assert.equal(enabled[0].code, 'IN-UP');
  assert.equal(enabled[0].districts.length, 75);
  assert.deepEqual(enabled[0].districts, UP_DISTRICTS);

  const disabled = STATES.filter((s) => s.code !== 'IN-UP');
  assert.equal(disabled.length, 35);
  for (const s of disabled) {
    assert.equal(s.districts, null, `expected ${s.code} to have null districts`);
  }
});

test('districtsForState returns districts for IN-UP and empty array otherwise', () => {
  assert.deepEqual(districtsForState('IN-UP'), UP_DISTRICTS);
  assert.equal(districtsForState('IN-UP').length, 75);
  assert.deepEqual(districtsForState('IN-MH'), []);
  assert.deepEqual(districtsForState('IN-DL'), []);
  assert.deepEqual(districtsForState(''), []);
  assert.deepEqual(districtsForState('UNKNOWN'), []);
});
