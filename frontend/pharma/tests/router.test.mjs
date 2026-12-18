import test from 'node:test';
import assert from 'node:assert/strict';
import { match } from '../src/js/app/router.js';

test('router matches all dashboard routes', () => {
  assert.deepEqual(match('/app/'), { name: 'home', params: {} });
  assert.deepEqual(match('/app'), { name: 'home', params: {} });
  assert.deepEqual(match('/app/signin'), { name: 'signin', params: {} });
  assert.deepEqual(match('/app/shop'), { name: 'shop', params: {} });
  assert.deepEqual(match('/app/licences'), { name: 'licences', params: {} });
  assert.deepEqual(match('/app/pharmacists'), { name: 'pharmacists', params: {} });
  assert.deepEqual(match('/app/stock'), { name: 'stock', params: {} });
  assert.deepEqual(match('/app/stock/abc'), { name: 'medicine', params: { medicineId: 'abc' } });
  assert.deepEqual(match('/app/import'), { name: 'import', params: {} });
  assert.deepEqual(match('/app/import/job-42'), { name: 'importJob', params: { jobId: 'job-42' } });
  assert.deepEqual(match('/app/prices'), { name: 'prices', params: {} });
  assert.deepEqual(match('/app/publish'), { name: 'publish', params: {} });
  assert.deepEqual(match('/app/sign'), { name: 'sign', params: {} });
  assert.deepEqual(match('/app/staff'), { name: 'staff', params: {} });
  assert.deepEqual(match('/app/settings'), { name: 'settings', params: {} });
  assert.deepEqual(match('/app/does-not-exist'), { name: 'notFound', params: {} });
  assert.deepEqual(match('/app/stock/a/b'), { name: 'notFound', params: {} });
});
