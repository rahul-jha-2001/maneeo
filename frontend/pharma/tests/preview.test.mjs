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

test('previewModel falls back to "pharmacy" for pure Devanagari names', () => {
  const m = previewModel('शर्मा मेडिकल', '', 'hi');
  assert.equal(m.name, 'शर्मा मेडिकल');
  assert.equal(m.isExample, false);
  assert.equal(m.slugHint, 'pharmacy');
});

test('addressHint shows the unknown code as dots for a typed name', () => {
  assert.equal(previewModel('Gupta Medicos', '').addressHint, 'gupta-medicos-••••••');
  // The example shop shows a whole address, shaped like a real one.
  assert.equal(previewModel('', '').addressHint, 'sharma-medical-store-k3x9q2');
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
  // Too short or reserved: the backend uses "pharmacy" before the code.
  assert.equal(previewModel('AB', '').slugHint, 'pharmacy');
  assert.equal(previewModel('App', '').slugHint, 'pharmacy');
  // The name part leaves room for "-" and the six-character code.
  assert.equal(previewModel('a'.repeat(80), '').slugHint, 'a'.repeat(53));
});

test('typed name without a district does not borrow the example district', () => {
  assert.equal(previewModel('Gupta Medicos', '').district, '');
});
