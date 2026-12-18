import { el, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { getLang, setLang, t } from '../../i18n.js';

export async function render(root, ctx) {
  const lang = getLang();
  const { api, premises, isOwner, refreshSession, navigate, signOut } = ctx;
  document.title = `${t('settings.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  screen.appendChild(el('div', { class: 'screen-head' }, el('h1', {}, t('settings.title', {}, lang))));

  const noticeSlot = el('div', { 'aria-live': 'polite' });
  screen.appendChild(noticeSlot);

  // Language card
  screen.appendChild(
    el(
      'div',
      { class: 'card item-card__head' },
      el('div', {}, el('h2', {}, t('settings.language', {}, lang))),
      el(
        'div',
        { class: 'lang-toggle', role: 'group', 'aria-label': t('settings.language', {}, lang) },
        el('button', { type: 'button', 'aria-pressed': lang === 'en' ? 'true' : 'false', onClick: () => setLang('en') }, 'EN'),
        el('button', { type: 'button', 'aria-pressed': lang === 'hi' ? 'true' : 'false', lang: 'hi', onClick: () => setLang('hi') }, 'हिं')
      )
    )
  );

  // Shop details link
  screen.appendChild(
    el(
      'div',
      { class: 'card item-card__head' },
      el('div', {}, el('h2', {}, t('settings.shopDetails', {}, lang)), el('p', { class: 'screen-sub shop-title-wrap' }, premises.name)),
      el('a', { class: 'btn btn-secondary', href: '/app/shop', 'data-link': '' }, t('settings.editShop', {}, lang))
    )
  );

  // Exports (owner only)
  if (isOwner()) {
    const exports = [
      { path: 'medicines.csv', label: t('settings.exportMedicines', {}, lang) },
      { path: 'movements.csv', label: t('settings.exportMovements', {}, lang) },
      { path: 'publications.json', label: t('settings.exportPublications', {}, lang) },
      { path: 'audit.json', label: t('settings.exportAudit', {}, lang) },
    ];
    const exportRow = el('div', { class: 'form-actions' });
    for (const ex of exports) {
      const btn = el('button', { type: 'button', class: 'btn btn-secondary btn-sm' }, ex.label);
      btn.addEventListener(
        'click',
        oncePending(btn, async () => {
          noticeSlot.textContent = '';
          try {
            await api.download(`/api/premises/${premises.id}/export/${ex.path}`, `${premises.slug}-${ex.path}`);
          } catch (err) {
            noticeSlot.appendChild(el('div', { class: 'banner banner--error', role: 'alert' }, errorMessage(err, lang)));
          }
        })
      );
      exportRow.appendChild(btn);
    }
    screen.appendChild(
      el('div', { class: 'card app-form' }, el('h2', {}, t('settings.exportsTitle', {}, lang)), exportRow)
    );
  }

  // Sign out card
  const signOutBtn = el('button', { type: 'button', class: 'btn btn-secondary' }, t('common.signOut', {}, lang));
  signOutBtn.addEventListener('click', oncePending(signOutBtn, async () => signOut()));
  screen.appendChild(el('div', { class: 'card item-card__head' }, el('strong', {}, ctx.session?.phone_number || ''), signOutBtn));

  // Danger zone: Close premises (owner only)
  if (isOwner()) {
    const closeErr = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
    const slugInput = el('input', {
      id: 'close-confirm-slug',
      type: 'text',
      class: 'input',
      autocomplete: 'off',
      placeholder: premises.slug,
    });
    const closeBtn = el('button', { type: 'submit', class: 'btn btn-danger', disabled: true }, t('settings.closeBtn', {}, lang));

    slugInput.addEventListener('input', () => {
      closeBtn.disabled = slugInput.value.trim() !== premises.slug;
    });

    const closeForm = el(
      'form',
      { class: 'card danger-zone app-form', novalidate: '' },
      el('h2', {}, t('settings.dangerTitle', {}, lang)),
      el('p', {}, t('settings.dangerDesc', { slug: premises.slug }, lang)),
      closeErr,
      el(
        'div',
        { class: 'field' },
        el('label', { for: 'close-confirm-slug' }, t('settings.confirmSlugLabel', { slug: premises.slug }, lang)),
        slugInput
      ),
      el('div', { class: 'form-actions' }, closeBtn)
    );

    const doClose = oncePending(closeBtn, async () => {
      closeErr.hidden = true;
      const typed = slugInput.value.trim();
      if (typed !== premises.slug) {
        closeErr.textContent = t('errors.confirmSlugMismatch', {}, lang);
        closeErr.hidden = false;
        return;
      }
      try {
        await api.post(`/api/premises/${premises.id}/close`, { confirm_slug: typed });
        await refreshSession();
        navigate('/app/', { replace: true });
      } catch (err) {
        closeErr.textContent = errorMessage(err, lang);
        closeErr.hidden = false;
      }
    });

    closeForm.addEventListener('submit', (e) => {
      e.preventDefault();
      doClose();
    });
    screen.appendChild(closeForm);
  }

  root.appendChild(screen);
}
