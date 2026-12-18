import { el, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { formatDate } from '../../format.js';
import { getLang, t } from '../../i18n.js';
import { renderPublicView } from '../../public.js';
import { viewModel } from '../../snapshot.js';
import { loadPrivateImage } from '../upload.js';

function findingHref(code) {
  if (code === 'licence_present' || code === 'licence_expiring') return '/app/licences';
  if (code === 'pharmacist_present' || code === 'pharmacist_photo') return '/app/pharmacists';
  if (code === 'has_stock_items' || code === 'medicine_prices' || code === 'stock_fresh' || code === 'unknown_stock_items') {
    return '/app/stock';
  }
  return '/app/shop';
}

function makeUuid() {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return crypto.randomUUID();
  }
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (ch) => {
    const r = Math.floor(Math.random() * 16);
    const v = ch === 'x' ? r : (r & 0x3) | 0x8;
    return v.toString(16);
  });
}

function showUnpublishDialog(root, lang) {
  return new Promise((resolve) => {
    const dlg = el(
      'dialog',
      { class: 'app-dialog' },
      el('h2', {}, t('publish.unpublishConfirmTitle', {}, lang)),
      el('p', {}, t('publish.unpublishConfirmBody', {}, lang)),
      el(
        'div',
        { class: 'app-dialog__actions' },
        el(
          'button',
          {
            type: 'button',
            class: 'btn btn-secondary btn-sm',
            onClick: () => {
              dlg.close();
              dlg.remove();
              resolve(false);
            },
          },
          t('common.cancel', {}, lang)
        ),
        el(
          'button',
          {
            type: 'button',
            class: 'btn btn-danger btn-sm',
            onClick: () => {
              dlg.close();
              dlg.remove();
              resolve(true);
            },
          },
          t('publish.unpublishBtn', {}, lang)
        )
      )
    );
    dlg.addEventListener('cancel', () => {
      dlg.remove();
      resolve(false);
    });
    root.appendChild(dlg);
    dlg.showModal();
  });
}

export async function render(root, ctx) {
  const lang = getLang();
  const { api, isOwner, refreshPremises } = ctx;
  let currentPremises = ctx.premises;
  document.title = `${t('publish.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  root.appendChild(screen);

  if (!isOwner()) {
    screen.appendChild(
      el(
        'div',
        { class: 'card app-form' },
        el('h1', {}, t('publish.title', {}, lang)),
        el('p', { class: 'screen-sub' }, t('publish.ownerOnly', {}, lang)),
        el('div', { class: 'form-actions' }, el('a', { class: 'btn btn-secondary', href: '/app/', 'data-link': '' }, t('nav.home', {}, lang)))
      )
    );
    return;
  }

  screen.appendChild(el('p', { class: 'screen-sub' }, t('common.loading', {}, lang)));

  let notice = null;

  async function refresh() {
    const [preview, history] = await Promise.all([
      api.get(`/api/premises/${currentPremises.id}/publication/preview`),
      api.get(`/api/premises/${currentPremises.id}/publications?limit=25`),
    ]);
    draw(preview, Array.isArray(history?.items) ? history.items : []);
  }

  function draw(preview, history) {
    screen.textContent = '';

    const findings = Array.isArray(preview?.findings) ? preview.findings : [];
    const blockers = findings.filter((f) => f.blocking);
    const warnings = findings.filter((f) => !f.blocking);
    const isPublished = Boolean(currentPremises.current_publication_id);
    const pharmaUrl = (document.body?.dataset?.pharmaUrl || window.location.origin).replace(/\/$/, '');
    const publicUrl = `${pharmaUrl}/p/${currentPremises.slug}`;

    const publishBtn = el(
      'button',
      {
        type: 'button',
        id: 'publish-page-btn',
        class: 'btn btn-primary',
        disabled: blockers.length > 0,
      },
      t('publish.publishBtn', {}, lang)
    );

    publishBtn.addEventListener(
      'click',
      oncePending(publishBtn, async () => {
        notice = null;
        publishBtn.textContent = t('publish.publishing', {}, lang);
        try {
          await api.post(
            `/api/premises/${currentPremises.id}/publication`,
            {},
            { headers: { 'Idempotency-Key': makeUuid() } }
          );
          currentPremises = (await refreshPremises()) || currentPremises;
          notice = { kind: 'ok', text: t('publish.publishedBanner', {}, lang) };
          await refresh();
        } catch (err) {
          notice = { kind: 'error', text: errorMessage(err, lang) };
          draw(preview, history);
        } finally {
          publishBtn.textContent = t('publish.publishBtn', {}, lang);
        }
      })
    );

    const headActions = el('div', { class: 'screen-head__actions' }, publishBtn);
    if (isPublished) {
      const unpubBtn = el(
        'button',
        { type: 'button', id: 'unpublish-page-btn', class: 'btn btn-secondary' },
        t('publish.unpublishBtn', {}, lang)
      );
      unpubBtn.addEventListener(
        'click',
        oncePending(unpubBtn, async () => {
          const ok = await showUnpublishDialog(root, lang);
          if (!ok) return;
          notice = null;
          try {
            await api.del(`/api/premises/${currentPremises.id}/publication`);
            currentPremises = (await refreshPremises()) || currentPremises;
            await refresh();
          } catch (err) {
            notice = { kind: 'error', text: errorMessage(err, lang) };
            draw(preview, history);
          }
        })
      );
      headActions.appendChild(unpubBtn);
    }

    screen.appendChild(
      el(
        'div',
        { class: 'screen-head screen-head--row' },
        el('div', {}, el('h1', {}, t('publish.title', {}, lang))),
        headActions
      )
    );

    if (notice) {
      screen.appendChild(
        el(
          'div',
          {
            class: `banner ${notice.kind === 'error' ? 'banner--error' : 'banner--ok'}`,
            role: notice.kind === 'error' ? 'alert' : 'status',
          },
          notice.text
        )
      );
    }

    if (isPublished) {
      screen.appendChild(
        el(
          'div',
          { class: 'card pub-status-card' },
          el(
            'div',
            { class: 'pub-status-card__info' },
            el('span', { class: 'screen-sub' }, t('home.publicLink', {}, lang)),
            el('a', { class: 'pub-status-card__url', href: `/p/${currentPremises.slug}`, target: '_blank', rel: 'noopener' }, publicUrl)
          ),
          el(
            'div',
            { class: 'pub-status-card__actions' },
            el('a', { class: 'btn btn-primary btn-sm', href: '/app/sign', 'data-link': '' }, t('publish.openSign', {}, lang))
          )
        )
      );
    }

    if (blockers.length > 0) {
      const list = el('ul', { class: 'checklist-rows' });
      for (const f of blockers) {
        list.appendChild(
          el(
            'li',
            { class: 'checklist-row' },
            el('span', {}, f.message),
            el('a', { class: 'btn btn-secondary btn-sm', href: findingHref(f.code), 'data-link': '' }, t('publish.fix', {}, lang))
          )
        );
      }
      screen.appendChild(
        el('div', { class: 'card app-form' }, el('h2', {}, t('publish.blockersTitle', {}, lang)), list)
      );
    }

    if (warnings.length > 0) {
      const list = el('ul', { class: 'checklist-rows' });
      for (const f of warnings) {
        list.appendChild(
          el(
            'li',
            { class: 'checklist-row' },
            el('span', {}, f.message),
            el('a', { class: 'btn btn-ghost btn-sm', href: findingHref(f.code), 'data-link': '' }, t('publish.fix', {}, lang))
          )
        );
      }
      screen.appendChild(
        el('div', { class: 'card app-form' }, el('h2', {}, t('publish.warningsTitle', {}, lang)), list)
      );
    }

    // Framed public page preview reusing viewModel + renderPublicView
    const previewContainer = el('div', { class: 'preview-frame' });
    const vm = viewModel(
      {
        snapshot: preview.snapshot,
        stock_verified_at: currentPremises.stock_verified_at,
        published_at: history[0]?.published_at || null,
      },
      new Date()
    );
    renderPublicView(previewContainer, vm, {
      lang,
      showFooter: false,
      idPrefix: 'preview',
      resolveImage: (url, img) => loadPrivateImage(api, url, img),
      resolveDownload: (url, filename) => api.download(url, filename),
    });

    screen.appendChild(
      el(
        'section',
        { class: 'app-screen' },
        el('h2', {}, t('publish.previewTitle', {}, lang)),
        previewContainer
      )
    );

    // Publication history
    const histSection = el('section', { class: 'app-screen' }, el('h2', {}, t('publish.historyTitle', {}, lang)));
    if (history.length === 0) {
      histSection.appendChild(el('div', { class: 'card' }, el('p', { class: 'screen-sub' }, t('publish.noHistory', {}, lang))));
    } else {
      const tbody = el(
        'tbody',
        {},
        ...history.map((h) =>
          el(
            'tr',
            {},
            el('td', { class: 'num' }, `#${h.sequence}`),
            el('td', {}, formatDate(h.published_at, lang)),
            el('td', {}, h.stock_verified_at ? formatDate(h.stock_verified_at, lang) : '—'),
            el('td', {}, h.rule_id)
          )
        )
      );
      histSection.appendChild(
        el(
          'div',
          { class: 'app-table-wrap' },
          el(
            'table',
            { class: 'app-table' },
            el(
              'thead',
              {},
              el(
                'tr',
                {},
                el('th', { class: 'num' }, '#'),
                el('th', {}, 'Published'),
                el('th', {}, 'Stock verified'),
                el('th', {}, 'Rule')
              )
            ),
            tbody
          )
        )
      );
    }
    screen.appendChild(histSection);
  }

  await refresh();
}
