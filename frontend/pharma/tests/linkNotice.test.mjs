import test from 'node:test';
import assert from 'node:assert/strict';
import { shouldShowLinkNotice } from '../src/js/app/screens/home.js';
import { STRINGS } from '../src/js/strings.js';

test('shouldShowLinkNotice reflects link_notice_pending', () => {
  assert.equal(shouldShowLinkNotice({ link_notice_pending: true }), true);
  assert.equal(shouldShowLinkNotice({ link_notice_pending: false }), false);
  assert.equal(shouldShowLinkNotice({}), false);
  assert.equal(shouldShowLinkNotice(null), false);
  assert.equal(shouldShowLinkNotice(undefined), false);
});

test('link change strings exist in EN and HI', () => {
  for (const key of [
    'home.linkChangedTitle',
    'home.linkChangedBody',
    'home.linkChangedDismiss',
    'shop.renamePublishPending',
    'shop.publishAgain',
    'shop.printQrSign',
  ]) {
    assert.ok(STRINGS.en[key], `en ${key}`);
    assert.ok(STRINGS.hi[key], `hi ${key}`);
  }
});

test('the Home reminder comes after publishing, so it does not ask to publish again', () => {
  // The link only moves when the new name is published (backend
  // links.follow_published_name), so by the time Home shows this the
  // page is already live under the new link.
  assert.doesNotMatch(STRINGS.en['home.linkChangedBody'], /publish again/i);
  assert.doesNotMatch(STRINGS.hi['home.linkChangedBody'], /फिर से पब्लिश/);
});
