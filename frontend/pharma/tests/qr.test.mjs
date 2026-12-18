import test from 'node:test';
import assert from 'node:assert/strict';
import { qrSvg } from '../src/js/qr.js';

test('qrSvg returns deterministic SVG markup with rect/path modules', () => {
  const url = 'https://pharma.maneeo.shop/p/x';
  const svg1 = qrSvg(url);
  const svg2 = qrSvg(url);

  assert.equal(typeof svg1, 'string');
  assert.ok(svg1.startsWith('<svg'), 'Expected SVG string starting with <svg');
  assert.ok(svg1.includes('<rect') || svg1.includes('<path'), 'Expected <rect or <path in QR SVG');
  assert.equal(svg1, svg2, 'Expected identical output for identical input');
});
