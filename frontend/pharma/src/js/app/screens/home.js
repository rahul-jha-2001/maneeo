import { el, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { daysSince, formatDate, isStale } from '../../format.js';
import { getLang, t } from '../../i18n.js';
import { confirmLocked, lockedConfirmButton } from '../stockConfirm.js';
import { pageChecklist, readyCount, toChecklist, visibleChecklistRows } from '../../readiness.js';

function svgIcon(kind) {
  const ns = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(ns, 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('class', 'icon');
  svg.setAttribute('aria-hidden', 'true');
  const paths =
    kind === 'check'
      ? ['M20 6 9 17l-5-5']
      : kind === 'warn'
        ? ['M12 9v4', 'M12 17h.01', 'M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0Z']
        : ['M12 8v5', 'M12 16h.01', 'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20Z'];
  for (const d of paths) {
    const p = document.createElementNS(ns, 'path');
    p.setAttribute('d', d);
    svg.appendChild(p);
  }
  return svg;
}

function stockVerifiedText(iso, lang) {
  if (!iso) return t('home.neverVerified', {}, lang);
  const days = daysSince(iso);
  if (days === 0) return t('home.verifiedToday', {}, lang);
  return t('home.verifiedAgo', { days }, lang);
}

export function shouldShowLinkNotice(premises) {
  return Boolean(premises?.link_notice_pending);
}

export async function render(root, ctx) {
  const lang = getLang();
  const { api, premises, isOwner, refreshPremises, setPremises } = ctx;
  document.title = `${premises.name} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  screen.appendChild(el('p', { class: 'screen-sub' }, t('common.loading', {}, lang)));
  root.appendChild(screen);

  const [readiness, pubs, meds] = await Promise.all([
    api.get(`/api/premises/${premises.id}/readiness`),
    api.get(`/api/premises/${premises.id}/publications?limit=1`),
    api.get(`/api/premises/${premises.id}/medicines?limit=1`),
  ]);

  const currentPub = premises.current_publication_id
    ? (pubs.items || []).find((p) => p.id === premises.current_publication_id) || (pubs.items || [])[0] || null
    : null;
  const isPublished = Boolean(premises.current_publication_id);
  const stale = isStale(premises.stock_verified_at);
  const checklist = toChecklist(readiness, { isPublished, stockStale: stale });
  const pageItems = pageChecklist(checklist, { isPublished });
  const done = readyCount(pageItems);
  const pharmaUrl = (document.body?.dataset?.pharmaUrl || window.location.origin).replace(/\/$/, '');
  const publicUrl = `${pharmaUrl}/p/${premises.slug}`;

  screen.textContent = '';

  // Header
  const typeLabel = premises.pharmacy_type === 'hospital' ? t('common.hospital', {}, lang) : t('common.retail', {}, lang);
  const subtitleParts = [premises.district || premises.city, typeLabel].filter(Boolean);

  const headLeft = el(
    'div',
    {},
    el('h1', { class: 'shop-title-wrap' }, premises.name),
    el('p', { class: 'screen-sub' }, subtitleParts.join(' — '))
  );

  const headRow = el('div', { class: 'screen-head screen-head--row' }, headLeft);
  if (isOwner()) {
    headRow.appendChild(
      el(
        'div',
        { class: 'screen-head__actions' },
        el('a', { class: 'btn btn-primary', href: '/app/publish', 'data-link': '' }, t('home.publish', {}, lang))
      )
    );
  }
  screen.appendChild(headRow);

  // Notice banner area (live feedback for stock confirm etc.)
  const noticeSlot = el('div', { 'aria-live': 'polite' });
  screen.appendChild(noticeSlot);

  if (readiness.last_publish_error) {
    screen.appendChild(
      el(
        'div',
        { class: 'banner banner--warn', role: 'status' },
        svgIcon('warn'),
        el('span', {}, t('home.lastPublishError', { error: readiness.last_publish_error }, lang))
      )
    );
  }

  // Published status card. After a publish moved the page link it turns
  // into the reminder to put up the new counter sign, until dismissed.
  if (isPublished) {
    const pubDateText = currentPub?.published_at
      ? t('home.publishedOn', { date: formatDate(currentPub.published_at, lang) }, lang)
      : t('home.publicLink', {}, lang);

    const buildPubCard = (linkChanged) => {
      const copyBtn = el('button', { type: 'button', class: 'btn btn-secondary btn-sm' }, t('common.copy', {}, lang));
      copyBtn.addEventListener('click', async () => {
        try {
          await navigator.clipboard.writeText(publicUrl);
          copyBtn.textContent = t('common.copied', {}, lang);
          setTimeout(() => {
            copyBtn.textContent = t('common.copy', {}, lang);
          }, 2500);
        } catch {
          // Fallback: select via prompt-free no-op
        }
      });
      const signLink = el(
        'a',
        { class: 'btn btn-primary btn-sm', href: '/app/sign', 'data-link': '' },
        t(linkChanged ? 'home.linkChangedPrint' : 'nav.sign', {}, lang)
      );
      const urlLink = el(
        'a',
        { class: 'pub-status-card__url', href: `/p/${premises.slug}`, target: '_blank', rel: 'noopener' },
        publicUrl
      );

      if (!linkChanged) {
        return el(
          'div',
          { class: 'card pub-status-card' },
          el('div', { class: 'pub-status-card__info' }, el('span', { class: 'screen-sub' }, pubDateText), urlLink),
          el('div', { class: 'pub-status-card__actions' }, copyBtn, signLink)
        );
      }

      const dismissBtn = el(
        'button',
        { type: 'button', class: 'btn btn-ghost btn-sm' },
        t('home.linkChangedDismiss', {}, lang)
      );
      const card = el(
        'div',
        { class: 'card pub-status-card pub-status-card--warn', role: 'status' },
        el(
          'div',
          { class: 'pub-status-card__info' },
          el('p', { class: 'pub-status-card__title' }, svgIcon('warn'), t('home.linkChangedTitle', {}, lang)),
          urlLink,
          el('p', { class: 'pub-status-card__note' }, t('home.linkChangedBody', {}, lang))
        ),
        el('div', { class: 'pub-status-card__actions' }, copyBtn, signLink, dismissBtn)
      );
      dismissBtn.addEventListener(
        'click',
        oncePending(dismissBtn, async () => {
          noticeSlot.textContent = '';
          try {
            const updated = await api.post(`/api/premises/${premises.id}/link-notice/dismiss`, {});
            setPremises(updated);
            card.replaceWith(buildPubCard(false));
          } catch (err) {
            noticeSlot.appendChild(
              el('div', { class: 'banner banner--error', role: 'alert' }, errorMessage(err, lang))
            );
          }
        })
      );
      return card;
    };

    screen.appendChild(buildPubCard(shouldShowLinkNotice(premises)));
  }

  // Readiness checklist card
  const checklistCard = el('section', { class: 'card checklist-card', 'aria-labelledby': 'readiness-heading' });
  checklistCard.appendChild(
    el(
      'div',
      { class: 'checklist-card__head' },
      el('h2', { id: 'readiness-heading' }, t('common.readyCount', { done, total: pageItems.length }, lang)),
      (() => {
        const onlyStale = pageItems.every((item) => item.done || item.stale);
        const [chip, key] =
          done === pageItems.length
            ? ['ready', 'common.ready']
            : onlyStale
              ? ['danger', 'home.stockOutOfDate']
              : ['missing', 'common.missing'];
        return el('span', { class: `status-chip status-chip--${chip}` }, t(key, {}, lang));
      })()
    )
  );

  const listEl = el('ul', { class: 'checklist-rows' });
  for (const item of visibleChecklistRows(checklist, { isPublished })) {
    const titleText = t(`checklist.${item.key}`, {}, lang);
    const state = item.done ? 'ready' : item.stale ? 'stale' : 'missing';
    const chipText = t(
      state === 'ready' ? 'common.ready' : state === 'stale' ? 'home.stockOutOfDate' : 'common.missing',
      {},
      lang
    );
    const chipClass = `status-chip status-chip--${state === 'ready' ? 'ready' : state === 'stale' ? 'danger' : 'missing'}`;
    const dotClass = `checklist-dot checklist-dot--${state === 'ready' ? 'done' : state === 'stale' ? 'danger' : 'missing'}`;

    let detailText = item.detail;
    if (item.key === 'stock') {
      const countPart = t('stock.count', { count: meds.total ?? 0 }, lang);
      const verifiedPart = stockVerifiedText(premises.stock_verified_at, lang);
      detailText = [countPart, verifiedPart, item.detail].filter(Boolean).join(' — ');
      if (confirmLocked(premises.stock_verified_at)) {
        detailText = `${detailText}${lang === 'hi' ? '।' : '.'} ${t('home.confirmLockedHint', {}, lang)}`;
      }
    } else if (item.key === 'qr') {
      detailText = item.done ? t('checklist.readyForSign', {}, lang) : t('checklist.publishToGetQr', {}, lang);
    }

    const actions = el('div', { class: 'checklist-row__actions' });
    if (item.key === 'stock') {
      const confirmBtn = el(
        'button',
        { type: 'button', class: 'btn btn-secondary btn-sm' },
        t('home.confirmStock', {}, lang)
      );
      const runConfirm = oncePending(confirmBtn, async () => {
        noticeSlot.textContent = '';
        try {
          await api.post(`/api/premises/${premises.id}/stock/confirm`, {});
          const freshPremises = (await refreshPremises()) || ctx.premises;
          await render(root, { ...ctx, premises: freshPremises });
          const freshNotice = root.querySelector('[aria-live="polite"]');
          if (freshNotice) {
            freshNotice.appendChild(
              el('div', { class: 'banner banner--ok', role: 'status' }, t('home.stockConfirmed', {}, lang))
            );
          }
        } catch (err) {
          noticeSlot.appendChild(
            el('div', { class: 'banner banner--error', role: 'alert' }, errorMessage(err, lang))
          );
        }
      });
      confirmBtn.addEventListener('click', runConfirm);

      actions.appendChild(
        el('a', { class: 'btn btn-primary btn-sm', href: '/app/import', 'data-link': '' }, t('home.uploadStock', {}, lang))
      );
      actions.appendChild(confirmLocked(premises.stock_verified_at) ? lockedConfirmButton(lang) : confirmBtn);
    } else if (item.key === 'qr' && !item.done && !isOwner()) {
      actions.appendChild(el('span', { class: 'screen-sub' }, t('publish.ownerOnly', {}, lang)));
    } else {
      actions.appendChild(
        el(
          'a',
          { class: 'btn btn-secondary btn-sm', href: item.href, 'data-link': '' },
          item.done ? t('common.open', {}, lang) : t('common.add', {}, lang)
        )
      );
    }

    const row = el(
      'li',
      { class: 'checklist-row' },
      el(
        'div',
        { class: 'checklist-row__body' },
        el(
          'div',
          { class: 'checklist-row__title-line' },
          el(
            'span',
            { class: dotClass },
            svgIcon(state === 'ready' ? 'check' : state === 'stale' ? 'warn' : 'missing')
          ),
          el('strong', {}, titleText),
          el('span', { class: chipClass }, chipText)
        ),
        detailText ? el('p', { class: 'checklist-row__detail' }, detailText) : null
      ),
      actions
    );
    listEl.appendChild(row);
  }

  checklistCard.appendChild(listEl);
  screen.appendChild(checklistCard);
}
