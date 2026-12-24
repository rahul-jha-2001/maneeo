import { el } from '../dom.js';
import { isStale } from '../format.js';
import { t } from '../i18n.js';

/** "Stock is correct" is locked once checked stock goes out of date: only a
 * new stock file brings it back (the server refuses with stock_out_of_date).
 * Never-checked stock is not locked, so a first confirm still works. */
export function confirmLocked(verifiedIso, now = new Date()) {
  return Boolean(verifiedIso) && isStale(verifiedIso, now);
}

function lockIcon() {
  const ns = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(ns, 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('class', 'icon');
  svg.setAttribute('aria-hidden', 'true');
  const rect = document.createElementNS(ns, 'rect');
  for (const [k, v] of Object.entries({ x: '4', y: '11', width: '16', height: '10', rx: '2' })) rect.setAttribute(k, v);
  const shackle = document.createElementNS(ns, 'path');
  shackle.setAttribute('d', 'M8 11V7a4 4 0 0 1 8 0v4');
  svg.append(rect, shackle);
  return svg;
}

/** The greyed, locked "Stock is correct" button shown while stock is out of date. */
export function lockedConfirmButton(lang) {
  return el(
    'button',
    {
      type: 'button',
      class: 'btn btn-secondary btn-sm btn--locked',
      disabled: true,
      title: t('home.confirmLockedHint', {}, lang),
    },
    lockIcon(),
    t('home.confirmStock', {}, lang)
  );
}
