import test from 'node:test';
import assert from 'node:assert/strict';
import { previewModel, signupHref } from '../src/js/preview.js';

test('previewModel returns example pharmacy when name is empty or whitespace', () => {
  const m1 = previewModel('', '', 'en');
  assert.equal(m1.name, 'Sharma Medical Store');
  assert.equal(m1.district, 'Lucknow');
  assert.equal(m1.isExample, true);
  assert.equal(m1.slugHint, 'sharma-medical-store');

  const m2 = previewModel('   ', 'Varanasi', 'en');
  assert.equal(m2.name, 'Sharma Medical Store');
  assert.equal(m2.district, 'Varanasi');
  assert.equal(m2.isExample, true);
});

test('previewModel normalizes spaces and generates ASCII slugHint', () => {
  const m = previewModel('  Gupta  Medicos ', 'Kanpur Nagar', 'en');
  assert.equal(m.name, 'Gupta Medicos');
  assert.equal(m.district, 'Kanpur Nagar');
  assert.equal(m.isExample, false);
  assert.equal(m.slugHint, 'gupta-medicos');
});

test('previewModel returns empty slugHint for pure Devanagari names', () => {
  const m = previewModel('शर्मा मेडिकल', '', 'hi');
  assert.equal(m.name, 'शर्मा मेडिकल');
  assert.equal(m.isExample, false);
  assert.equal(m.slugHint, '');
});

test('signupHref encodes name and district and returns /app/ when empty', () => {
  assert.equal(signupHref('A&B', 'Agra'), '/app/?name=A%26B&district=Agra');
  assert.equal(signupHref('', 'Agra'), '/app/');
  assert.equal(signupHref('  ', ''), '/app/');
  assert.equal(signupHref('Gupta Medicos', ''), '/app/?name=Gupta+Medicos');
});

test('slugHint matches the backend make_slug rule', () => {
  assert.equal(previewModel('R.K. Medicos', '').slugHint, 'r-k-medicos');
  assert.equal(previewModel("Shiv's Pharmacy", '').slugHint, 'shiv-s-pharmacy');
  assert.equal(previewModel('<b>& Co</b>', '').slugHint, 'b-co-b');
  assert.equal(previewModel('Café Médical', '').slugHint, 'cafe-medical');
  // Too short or reserved: the backend picks a random slug, so no hint.
  assert.equal(previewModel('AB', '').slugHint, '');
  assert.equal(previewModel('App', '').slugHint, '');
});

test('typed name without a district does not borrow the example district', () => {
  assert.equal(previewModel('Gupta Medicos', '').district, '');
});
