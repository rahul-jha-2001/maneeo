import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';

test('QR picture name carries the store link and the local date and time', async () => {
  const { qrPngFileName } = await import('../src/js/app/screens/sign.js');
  assert.equal(qrPngFileName('ramesh-drug-store-pudxn6', new Date(2026, 11, 4, 9, 5)), 'qr-ramesh-drug-store-pudxn6-20261204-0905.png');
  assert.equal(qrPngFileName('shop', new Date(2026, 0, 31, 23, 59)), 'qr-shop-20260131-2359.png');
});

test('QR library is loaded from versioned .js files, never .mjs', () => {
  for (const f of ['../src/js/qr.js', '../src/js/landing.js']) {
    const src = readFileSync(new URL(f, import.meta.url), 'utf8');
    assert.match(src, /vendor\/qrcode-\d+\.\d+\.\d+\.js/);
    assert.doesNotMatch(src, /\.mjs/);
  }
  const wrapper = readFileSync(new URL('../src/vendor/qrcode-2.0.4.js', import.meta.url), 'utf8');
  assert.match(wrapper, /qrcode-generator-2\.0\.4\/qrcode\.esm\.js/);
  assert.ok(existsSync(new URL('../src/vendor/qrcode-generator-2.0.4/qrcode.esm.js', import.meta.url)));
});
