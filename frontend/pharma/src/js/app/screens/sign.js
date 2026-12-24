import { el, oncePending } from '../../dom.js';
import { getLang, t } from '../../i18n.js';
import { qrPngBlob, qrSvg } from '../../qr.js';

/** A saved new name is not live yet: publish first, or the sign shows a name
 * the page does not, and the link will move when that name is published. */
export function signNeedsRepublish(premises) {
  return Boolean(premises?.current_publication_id && premises?.name_publish_pending);
}

/** Download name for the QR picture: store link plus local date and time, so
 * every new download is a separate file, e.g. qr-ramesh-drug-store-20261224-1305.png */
export function qrPngFileName(slug, now = new Date()) {
  const pad = (n) => String(n).padStart(2, '0');
  const stamp = `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}-${pad(now.getHours())}${pad(now.getMinutes())}`;
  return `qr-${slug}-${stamp}.png`;
}

export async function render(root, ctx) {
  const lang = getLang();
  const { premises } = ctx;
  document.title = `${t('sign.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  root.appendChild(screen);

  const isPublished = Boolean(premises.current_publication_id);
  const pharmaUrl = (document.body?.dataset?.pharmaUrl || window.location.origin).replace(/\/$/, '');
  const publicUrl = `${pharmaUrl}/p/${premises.slug}`;

  screen.appendChild(
    el('div', { class: 'screen-head sign-no-print' }, el('h1', {}, t('sign.title', {}, lang)))
  );

  if (!isPublished) {
    screen.appendChild(
      el(
        'div',
        { class: 'card app-form sign-no-print' },
        el('p', { class: 'screen-sub' }, t('sign.notPublished', {}, lang)),
        el(
          'div',
          { class: 'form-actions' },
          el('a', { class: 'btn btn-primary', href: '/app/publish', 'data-link': '' }, t('sign.goPublish', {}, lang)),
          el('button', { type: 'button', class: 'btn btn-secondary', disabled: true }, t('sign.print', {}, lang)),
          el('button', { type: 'button', class: 'btn btn-secondary', disabled: true }, t('sign.downloadPng', {}, lang))
        )
      )
    );
    return;
  }

  let size = 'a4';
  const applyPageClass = () => {
    document.documentElement.classList.remove('sign-page-a4', 'sign-page-a5');
    document.documentElement.classList.add(size === 'a5' ? 'sign-page-a5' : 'sign-page-a4');
  };
  applyPageClass();

  const a4Btn = el('button', { type: 'button', id: 'sign-size-a4', 'aria-pressed': 'true' }, t('sign.sizeA4', {}, lang));
  const a5Btn = el('button', { type: 'button', id: 'sign-size-a5', 'aria-pressed': 'false' }, t('sign.sizeA5', {}, lang));

  const qrBox = el('div', { class: 'sign-sheet__qr' });
  // Pure library SVG geometry (not user data), permitted in a dedicated container.
  qrBox.innerHTML = qrSvg(publicUrl, { margin: 4, ecc: 'M' });

  const sheet = el(
    'article',
    { class: 'sign-sheet', id: 'counter-sign-sheet' },
    el('h2', { class: 'sign-sheet__name' }, premises.name),
    qrBox,
    el('p', { class: 'sign-sheet__url' }, publicUrl),
    el(
      'div',
      { class: 'sign-sheet__copy' },
      el('p', { class: 'sign-sheet__en' }, t('landing.signScanEn', {}, 'en')),
      el('p', { class: 'sign-sheet__hi', lang: 'hi' }, t('landing.signScanHi', {}, 'hi'))
    ),
    el('p', { class: 'sign-sheet__credit' }, t('brand.name', {}, 'en'))
  );

  const setSize = (next) => {
    size = next;
    a4Btn.setAttribute('aria-pressed', next === 'a4' ? 'true' : 'false');
    a5Btn.setAttribute('aria-pressed', next === 'a5' ? 'true' : 'false');
    sheet.classList.toggle('sign-sheet--a5', next === 'a5');
    applyPageClass();
  };

  a4Btn.addEventListener('click', () => setSize('a4'));
  a5Btn.addEventListener('click', () => setSize('a5'));

  const printBtn = el(
    'button',
    {
      type: 'button',
      id: 'sign-print-btn',
      // Publishing comes first while a new name is not live yet.
      class: signNeedsRepublish(premises) ? 'btn btn-secondary' : 'btn btn-primary',
      onClick: () => {
        applyPageClass();
        window.print();
      },
    },
    t('sign.print', {}, lang)
  );

  const dlPngBtn = el(
    'button',
    { type: 'button', id: 'sign-download-png', class: 'btn btn-secondary' },
    t('sign.downloadPng', {}, lang)
  );
  dlPngBtn.addEventListener(
    'click',
    oncePending(dlPngBtn, async () => {
      const blob = await qrPngBlob(publicUrl, 1024, { margin: 4, ecc: 'M' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = qrPngFileName(premises.slug);
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 5000);
    })
  );

  if (signNeedsRepublish(premises)) {
    screen.appendChild(
      el(
        'div',
        { class: 'banner banner--warn sign-no-print', role: 'status' },
        el(
          'div',
          { class: 'banner__body' },
          el('strong', {}, t('sign.republishTitle', {}, lang)),
          el('p', {}, t('sign.republishBody', {}, lang)),
          el(
            'div',
            { class: 'banner__actions' },
            el('a', { class: 'btn btn-primary btn-sm', href: '/app/publish', 'data-link': '' }, t('shop.publishAgain', {}, lang))
          )
        )
      )
    );
  }

  screen.appendChild(
    el(
      'div',
      { class: 'card sign-controls sign-no-print' },
      el('div', { class: 'segmented', role: 'group', 'aria-label': t('a11y.paperSize', {}, lang) }, a4Btn, a5Btn),
      el('div', { class: 'sign-controls__actions' }, dlPngBtn, printBtn)
    )
  );

  screen.appendChild(el('div', { class: 'sign-stage' }, sheet));
}
