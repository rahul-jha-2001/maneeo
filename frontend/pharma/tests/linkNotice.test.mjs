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

test('home link changed strings exist in EN and HI', () => {
  assert.equal(STRINGS.en['home.linkChangedTitle'], 'Your page link changed');
  assert.equal(STRINGS.hi['home.linkChangedTitle'], 'आपके पेज का लिंक बदल गया है');
  assert.equal(
    STRINGS.en['home.linkChangedBody'],
    'Old links and QR signs still open your page. Publish again to show the new name, then print the new counter QR sign so customers see the new link.'
  );
  assert.equal(
    STRINGS.hi['home.linkChangedBody'],
    'पुराने लिंक और QR साइन से भी आपका पेज खुलेगा। नया नाम दिखाने के लिए फिर से पब्लिश करें, फिर काउंटर के लिए नया QR साइन प्रिंट करें ताकि ग्राहकों को नया लिंक दिखे।'
  );
  assert.equal(STRINGS.en['home.linkChangedDismiss'], "I've put up the new sign");
  assert.equal(STRINGS.hi['home.linkChangedDismiss'], 'नया साइन लगा दिया');
  assert.ok(STRINGS.en['shop.publishAgain'] && STRINGS.hi['shop.publishAgain']);
  assert.ok(STRINGS.en['shop.printQrSign'] && STRINGS.hi['shop.printQrSign']);
});
