import test from 'node:test';
import assert from 'node:assert/strict';
import { toChecklist, readyCount } from '../src/js/readiness.js';

// Fixture matching GET /api/premises/{id}/readiness (pharma/backend/src/publishing/router.py)
const PARTIAL_READINESS = {
  rule_id: 'in-up-retail-v1',
  findings: [
    {
      code: 'pharmacist_photo',
      blocking: true,
      message: 'Every publishable pharmacist must have a photo uploaded',
      details: { count: 1, pharmacist_ids: ['11111111-1111-1111-1111-111111111111'] },
    },
    {
      code: 'stock_fresh',
      blocking: false,
      message: 'Stock has not been verified within the last 7 days',
      details: { stale_after_days: 7 },
    },
  ],
  can_publish: false,
  last_publish_error: null,
};

const READY_READINESS = {
  rule_id: 'in-up-retail-v1',
  findings: [],
  can_publish: true,
  last_publish_error: null,
};

test('toChecklist returns four items in licence, pharmacist, stock, qr order', () => {
  const list = toChecklist(PARTIAL_READINESS, { isPublished: false });
  assert.deepEqual(
    list.map((item) => item.key),
    ['licence', 'pharmacist', 'stock', 'qr']
  );
  assert.equal(list[0].done, true);
  assert.equal(list[0].href, '/app/licences');

  assert.equal(list[1].done, false);
  assert.match(list[1].detail, /photo/i);
  assert.equal(list[1].href, '/app/pharmacists');

  // Stock older than 7 days is out of date, not ready.
  assert.equal(list[2].done, false);
  assert.equal(list[2].stale, true);
  assert.equal(list[2].href, '/app/stock');

  assert.equal(list[3].done, false);
  assert.equal(readyCount(list), 1);
});

test('toChecklist marks QR done only when a publication exists', () => {
  const unpublished = toChecklist(READY_READINESS, { isPublished: false });
  assert.equal(readyCount(unpublished), 3);
  assert.equal(unpublished[3].done, false);

  const published = toChecklist(READY_READINESS, { isPublished: true });
  assert.equal(readyCount(published), 4);
  assert.equal(published[3].done, true);
  assert.equal(published[3].href, '/app/sign');
});

test('once published, Home drops the QR row (the published panel has the sign button)', async () => {
  const { pageChecklist } = await import('../src/js/readiness.js');
  const list = toChecklist(READY_READINESS, { isPublished: true });
  assert.deepEqual(pageChecklist(list, { isPublished: true }).map((i) => i.key), ['licence', 'pharmacist', 'stock']);
  const draft = toChecklist(READY_READINESS, { isPublished: false });
  assert.deepEqual(pageChecklist(draft, { isPublished: false }).map((i) => i.key), ['licence', 'pharmacist', 'stock', 'qr']);
});

test('with everything ready Home shows only the weekly stock row', async () => {
  const { visibleChecklistRows } = await import('../src/js/readiness.js');
  const list = toChecklist(READY_READINESS, { isPublished: true });
  assert.deepEqual(visibleChecklistRows(list, { isPublished: true }).map((i) => i.key), ['stock']);
});

test('a ready row that still warns (licence expiring) stays visible', async () => {
  const { visibleChecklistRows } = await import('../src/js/readiness.js');
  const list = toChecklist(
    { ...READY_READINESS, findings: [{ code: 'licence_expiring', blocking: false, message: 'Licence expires soon' }] },
    { isPublished: true }
  );
  assert.deepEqual(visibleChecklistRows(list, { isPublished: true }).map((i) => i.key), ['licence', 'stock']);
});

test('while something is missing Home shows every row', async () => {
  const { visibleChecklistRows } = await import('../src/js/readiness.js');
  const list = toChecklist(PARTIAL_READINESS, { isPublished: false });
  assert.equal(visibleChecklistRows(list, { isPublished: false }).length, 4);
});

test('out of date stock is not ready, has no English server text, and does not open the list', async () => {
  const { visibleChecklistRows } = await import('../src/js/readiness.js');
  const readiness = {
    ...READY_READINESS,
    findings: [{ code: 'stock_fresh', blocking: false, message: 'Stock has not been verified within the last 7 days' }],
  };
  const list = toChecklist(readiness, { isPublished: true });
  const stock = list.find((i) => i.key === 'stock');
  assert.equal(stock.done, false);
  assert.equal(stock.stale, true);
  assert.equal(stock.detail, null);
  assert.deepEqual(visibleChecklistRows(list, { isPublished: true }).map((i) => i.key), ['stock']);
});

test('Home can mark stock out of date from its own 7-day check', () => {
  const list = toChecklist(READY_READINESS, { isPublished: true, stockStale: true });
  assert.equal(list.find((i) => i.key === 'stock').stale, true);
  const fresh = toChecklist(READY_READINESS, { isPublished: true, stockStale: false });
  assert.equal(fresh.find((i) => i.key === 'stock').done, true);
});
