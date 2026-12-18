import test from 'node:test';
import assert from 'node:assert/strict';
import { MAX_UPLOAD_BYTES, checkFile } from '../src/js/app/upload.js';

const DOC_TYPES = ['image/jpeg', 'image/png', 'application/pdf'];

test('checkFile returns too_large when file exceeds maxBytes', () => {
  const res = checkFile(
    { size: 6 * 1024 * 1024, type: 'image/png' },
    { maxBytes: MAX_UPLOAD_BYTES, types: DOC_TYPES }
  );
  assert.equal(res, 'too_large');
});

test('checkFile returns bad_type for disallowed MIME types', () => {
  const res = checkFile(
    { size: 1024 * 1024, type: 'image/gif' },
    { maxBytes: MAX_UPLOAD_BYTES, types: DOC_TYPES }
  );
  assert.equal(res, 'bad_type');
});

test('checkFile returns null for valid 1 MB PNG', () => {
  const res = checkFile(
    { size: 1024 * 1024, type: 'image/png' },
    { maxBytes: MAX_UPLOAD_BYTES, types: DOC_TYPES }
  );
  assert.equal(res, null);
});
