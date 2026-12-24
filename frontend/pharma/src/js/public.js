import { el, metaCell } from './dom.js';
import { formatDate, formatPaise, formatQty } from './format.js';
import { getLang, onLangChange, setLang, t, useStorePageLang } from './i18n.js';
import { debounce, filterMedicines, paginate } from './search.js';
import { canonicalPathForSlug, slugFromPath, viewModel } from './snapshot.js';

const CACHE_PREFIX = 'maneeo-pharma-p:';

function svgIcon(paths) {
  const ns = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(ns, 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('class', 'icon');
  svg.setAttribute('aria-hidden', 'true');
  for (const d of paths) {
    const p = document.createElementNS(ns, 'path');
    p.setAttribute('d', d);
    svg.appendChild(p);
  }
  return svg;
}

function warningIcon() {
  return svgIcon([
    'M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0Z',
    'M12 9v4',
    'M12 17h.01',
  ]);
}

function phoneIcon() {
  return svgIcon([
    'M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72c.12.96.36 1.9.7 2.81a2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45c.91.34 1.85.58 2.81.7A2 2 0 0 1 22 16.92Z',
  ]);
}

function buildLangToggle(lang) {
  const wrap = el('div', { class: 'lang-toggle', role: 'group', 'aria-label': t('a11y.language', {}, lang) });
  for (const code of ['en', 'hi']) {
    const btn = el(
      'button',
      {
        type: 'button',
        'data-lang-btn': code,
        ...(code === 'hi' ? { lang: 'hi' } : {}),
        'aria-pressed': code === lang ? 'true' : 'false',
        onClick: () => setLang(code),
      },
      code === 'en' ? 'EN' : 'हिं'
    );
    wrap.appendChild(btn);
  }
  return wrap;
}

/**
 * Render a public pharmacy viewModel into `root`.
 * Reused by the dashboard's Publish preview so preview and public page match exactly.
 */
export function renderPublicView(root, model, options = {}) {
  const lang = options.lang || getLang();
  const offlineSavedAt = options.offlineSavedAt || null;
  const resolveImage = typeof options.resolveImage === 'function' ? options.resolveImage : null;
  const resolveDownload = typeof options.resolveDownload === 'function' ? options.resolveDownload : null;
  const showFooter = options.showFooter !== false;

  root.textContent = '';

  const page = el('div', { class: 'pub-page' });

  // 1. Header
  const header = el('header', { class: 'pub-header' });
  const headerTop = el('div', { class: 'pub-header__top' });
  const nameBlock = el('div', { class: 'pub-header__identity' });
  nameBlock.appendChild(el('h1', { class: 'pub-header__name' }, model.header.name));
  const { address, district } = model.header;
  // Most addresses already name the district; don't print it twice.
  const showDistrict = district && !(address || '').toLowerCase().includes(district.toLowerCase());
  const locParts = [address, showDistrict ? district : null].filter(Boolean);
  if (locParts.length) nameBlock.appendChild(el('p', { class: 'pub-header__address' }, locParts.join(' · ')));

  const metaRow = el('div', { class: 'pub-header__meta' });
  if (model.header.contactPhone) {
    metaRow.appendChild(
      el('a', { class: 'pub-phone-link', href: `tel:${model.header.contactPhone.replace(/\s+/g, '')}` }, phoneIcon(), model.header.contactPhone)
    );
  }
  const updatedText = model.header.stockVerifiedAt
    ? t('public.stockUpdated', { date: formatDate(model.header.stockVerifiedAt, lang) }, lang)
    : t('public.stockNeverVerified', {}, lang);
  metaRow.appendChild(el('span', { class: `status-chip ${model.stale.is ? 'status-chip--danger' : 'status-chip--ready'}` }, updatedText));
  nameBlock.appendChild(metaRow);
  headerTop.appendChild(nameBlock);
  if (showFooter) headerTop.appendChild(buildLangToggle(lang));
  header.appendChild(headerTop);
  page.appendChild(header);

  if (offlineSavedAt) {
    page.appendChild(
      el('div', { class: 'banner banner--warn pub-banner', role: 'status' }, warningIcon(), el('p', {}, t('public.offlineBanner', { date: formatDate(offlineSavedAt, lang) }, lang)))
    );
  }
  if (model.stale.is) {
    const staleMsg = model.stale.days !== null
      ? t('public.staleBanner', { days: model.stale.days }, lang)
      : t('public.staleBannerNever', {}, lang);
    page.appendChild(el('div', { class: 'banner banner--error pub-banner', role: 'status' }, warningIcon(), el('p', {}, staleMsg)));
  }

  // 2. Drug licence
  const licSection = el('section', { class: 'pub-section', 'aria-labelledby': 'pub-licences-h' },
    el('h2', { id: 'pub-licences-h', class: 'pub-section__title' }, t('public.sectionLicence', {}, lang))
  );
  if (model.licences.length === 0) {
    licSection.appendChild(el('p', { class: 'pub-empty' }, t('common.none', {}, lang)));
  } else {
    const licGrid = el('div', { class: 'pub-card-grid' });
    for (const lic of model.licences) {
      const card = el('article', { class: 'card pub-info-card' },
        el('div', { class: 'pub-info-card__head' },
          el('span', { class: 'status-chip status-chip--ready' }, lic.licenceLabel),
          el('strong', { class: 'tabular pub-info-card__num' }, lic.number)
        )
      );
      if (lic.holderName) card.appendChild(el('p', { class: 'pub-info-card__line' }, t('public.holder', { name: lic.holderName }, lang)));
      if (lic.validUntil) card.appendChild(el('p', { class: 'pub-info-card__line' }, t('public.validUntil', { date: formatDate(lic.validUntil, lang) }, lang)));
      licGrid.appendChild(card);
    }
    licSection.appendChild(licGrid);
  }
  page.appendChild(licSection);

  // 3. Pharmacist
  const phSection = el('section', { class: 'pub-section', 'aria-labelledby': 'pub-pharmacists-h' },
    el('h2', { id: 'pub-pharmacists-h', class: 'pub-section__title' }, t('public.sectionPharmacist', {}, lang))
  );
  if (model.pharmacists.length === 0) {
    phSection.appendChild(el('p', { class: 'pub-empty' }, t('common.none', {}, lang)));
  } else {
    const phGrid = el('div', { class: 'pub-card-grid' });
    for (const ph of model.pharmacists) {
      const card = el('article', { class: 'card pub-pharmacist-card' });
      if (ph.photo) {
        const img = el('img', { class: 'pub-pharmacist-card__photo', alt: ph.name, width: 72, height: 72, loading: 'lazy' });
        if (resolveImage) resolveImage(ph.photo, img);
        else img.setAttribute('src', ph.photo);
        card.appendChild(img);
      } else {
        const initials = (ph.name || '?').split(/\s+/).filter(Boolean).slice(0, 2).map((w) => w[0].toUpperCase()).join('');
        card.appendChild(el('div', { class: 'pub-pharmacist-card__fallback', 'aria-hidden': 'true' }, initials));
      }
      const info = el('div', { class: 'pub-pharmacist-card__info' }, el('strong', { class: 'pub-pharmacist-card__name' }, ph.name));
      if (ph.registrationNumber) info.appendChild(el('p', { class: 'pub-info-card__line tabular' }, t('public.regNumber', { number: ph.registrationNumber }, lang)));
      if (ph.council) info.appendChild(el('p', { class: 'pub-info-card__line' }, ph.council));
      card.appendChild(info);
      phGrid.appendChild(card);
    }
    phSection.appendChild(phGrid);
  }
  page.appendChild(phSection);

  // 4. Stock (search first, debounced 150ms, MEDICINE_PAGE_SIZE at a time + Show more)
  const stockSection = el('section', { class: 'pub-section', 'aria-labelledby': 'pub-stock-h' },
    el('h2', { id: 'pub-stock-h', class: 'pub-section__title' }, t('public.sectionStock', {}, lang))
  );
  const searchId = options.idPrefix ? `${options.idPrefix}-stock-search` : 'pub-stock-search';
  const searchInput = el('input', {
    id: searchId,
    type: 'search',
    class: 'input',
    placeholder: t('public.searchPlaceholder', {}, lang),
    autocomplete: 'off',
  });
  stockSection.appendChild(el('div', { class: 'field pub-search' }, el('label', { for: searchId }, t('public.searchLabel', {}, lang)), searchInput));

  const liveCount = el('p', { class: 'pub-results-count', 'aria-live': 'polite' });
  stockSection.appendChild(liveCount);

  const headRow = el('tr', {},
    el('th', { scope: 'col' }, t('public.colMedicine', {}, lang)),
    el('th', { scope: 'col' }, t('public.colStrength', {}, lang)),
    el('th', { scope: 'col' }, t('public.colForm', {}, lang)),
    el('th', { scope: 'col' }, t('public.colMaker', {}, lang)),
    el('th', { scope: 'col', class: 'num' }, t('public.colQty', {}, lang)),
    ...(model.isHospital ? [el('th', { scope: 'col', class: 'num' }, t('public.colPtr', {}, lang)), el('th', { scope: 'col', class: 'num' }, t('public.colPtc', {}, lang))] : [])
  );
  const tbody = el('tbody');
  const tableWrap = el('div', { class: 'pub-table-wrap' }, el('table', { class: 'pub-table stack-table' }, el('thead', {}, headRow), tbody));
  stockSection.appendChild(tableWrap);

  const emptyState = el('p', { class: 'pub-empty', hidden: true });
  const showMoreBtn = el('button', { type: 'button', class: 'btn btn-secondary pub-more-btn', hidden: true }, t('common.showMore', {}, lang));
  stockSection.appendChild(emptyState);
  stockSection.appendChild(showMoreBtn);

  let filtered = model.medicines;
  let currentPage = 0;

  function appendRows(rows) {
    const frag = document.createDocumentFragment();
    for (const med of rows) {
      const nameCell = el('td', { class: 'pub-med-name cell-name' }, med.brand_name);
      if (med.generic_name) nameCell.appendChild(el('span', { class: 'pub-med-generic' }, med.generic_name));
      const tr = el('tr', {},
        nameCell,
        metaCell(med.strength),
        metaCell(med.dosage_form),
        metaCell(med.manufacturer),
        el('td', { class: 'num cell-qty', 'data-label': t('public.colQty', {}, lang) }, formatQty(med.quantity)),
        ...(model.isHospital
          ? [
              el('td', { class: 'num cell-price', 'data-label': t('public.colPtr', {}, lang) }, formatPaise(med.ptr)),
              el('td', { class: 'num cell-price', 'data-label': t('public.colPtc', {}, lang) }, formatPaise(med.ptc)),
            ]
          : [])
      );
      frag.appendChild(tr);
    }
    tbody.appendChild(frag);
  }

  function renderPage(reset) {
    if (reset) {
      currentPage = 0;
      tbody.textContent = '';
    }
    const { rows, hasMore } = paginate(filtered, currentPage);
    appendRows(rows);
    const shownCount = tbody.children.length;

    if (model.medicines.length === 0) {
      tableWrap.hidden = true;
      emptyState.hidden = false;
      emptyState.textContent = t('public.noStock', {}, lang);
      liveCount.textContent = '';
      showMoreBtn.hidden = true;
    } else if (filtered.length === 0) {
      tableWrap.hidden = true;
      emptyState.hidden = false;
      emptyState.textContent = t('public.noMatches', { query: searchInput.value.trim() }, lang);
      liveCount.textContent = t('public.resultsCount', { shown: 0, total: 0 }, lang);
      showMoreBtn.hidden = true;
    } else {
      tableWrap.hidden = false;
      emptyState.hidden = true;
      liveCount.textContent = t('public.resultsCount', { shown: shownCount, total: filtered.length }, lang);
      showMoreBtn.hidden = !hasMore;
    }
  }

  searchInput.addEventListener('input', debounce(() => {
    filtered = filterMedicines(model.medicines, searchInput.value);
    renderPage(true);
  }, 150));
  showMoreBtn.addEventListener('click', () => {
    currentPage += 1;
    renderPage(false);
  });
  renderPage(true);
  page.appendChild(stockSection);

  // 5. Manufacturer price lists
  if (model.priceLists.length > 0) {
    const list = el('ul', { class: 'pub-price-list' });
    for (const pl of model.priceLists) {
      const subParts = [pl.title, pl.versionLabel, pl.effectiveFrom ? formatDate(pl.effectiveFrom, lang) : null].filter(Boolean);
      const meta = el('div', { class: 'pub-price-item__meta' }, el('strong', {}, pl.manufacturer));
      if (subParts.length) meta.appendChild(el('p', { class: 'pub-info-card__line' }, subParts.join(' · ')));
      const li = el('li', { class: 'card pub-price-item' }, meta);
      if (pl.file) {
        li.appendChild(
          resolveDownload
            ? el('button', { type: 'button', class: 'btn btn-secondary btn-sm', onClick: () => resolveDownload(pl.file, `${pl.manufacturer || 'price-list'}.pdf`) }, t('common.download', {}, lang))
            : el('a', { class: 'btn btn-secondary btn-sm', href: pl.file, target: '_blank', rel: 'noopener noreferrer' }, t('common.download', {}, lang))
        );
      }
      list.appendChild(li);
    }
    page.appendChild(el('section', { class: 'pub-section', 'aria-labelledby': 'pub-prices-h' },
      el('h2', { id: 'pub-prices-h', class: 'pub-section__title' }, t('public.sectionPriceLists', {}, lang)),
      list
    ));
  }

  // 6. Footer
  if (showFooter) {
    const left = el('div', { class: 'pub-footer__left' }, el('a', { href: '/' }, t('brand.credit', {}, lang)));
    if (model.publishedAt) left.appendChild(el('span', { class: 'pub-footer__date' }, t('public.publishedOn', { date: formatDate(model.publishedAt, lang) }, lang)));
    page.appendChild(el('footer', { class: 'pub-footer' }, left));
  }

  root.appendChild(page);
}

function renderStatusState(root, kind, lang) {
  root.textContent = '';
  const titleKey = kind === 410 ? 'public.goneTitle' : 'public.notFoundTitle';
  const bodyKey = kind === 410 ? 'public.goneBody' : 'public.notFoundBody';

  const box = el(
    'section',
    { class: 'pub-state card' },
    el('h1', {}, t(titleKey, {}, lang)),
    el('p', {}, t(bodyKey, {}, lang)),
    el(
      'div',
      { class: 'pub-state__actions' },
      el('a', { class: 'btn btn-primary', href: '/' }, t('public.goHome', {}, lang)),
      buildLangToggle(lang)
    )
  );
  root.appendChild(box);
  document.title = `${t(titleKey, {}, lang)} — ${t('brand.name', {}, lang)}`;
}

function renderSkeleton(root) {
  root.textContent = '';
  root.appendChild(
    el(
      'div',
      { class: 'pub-skeleton', 'aria-busy': 'true', 'aria-label': t('common.loading') },
      el('div', { class: 'skel-line skel-line--title' }),
      el('div', { class: 'skel-line skel-line--sub' }),
      el('div', { class: 'skel-card' }),
      el('div', { class: 'skel-card' })
    )
  );
}

function saveCache(slug, data) {
  try {
    localStorage.setItem(
      `${CACHE_PREFIX}${slug}`,
      JSON.stringify({ savedAt: new Date().toISOString(), data })
    );
  } catch {
    // Quota or private browsing
  }
}

function readCache(slug) {
  try {
    const raw = localStorage.getItem(`${CACHE_PREFIX}${slug}`);
    if (!raw) return null;
    const parsed = JSON.parse(raw);
    if (parsed && parsed.data) return parsed;
  } catch {
    // Ignore invalid cache
  }
  return null;
}

async function bootPublicPage() {
  const root = document.getElementById('public-root');
  if (!root) return;

  useStorePageLang();
  const initialLang = getLang();
  document.documentElement.lang = initialLang;

  const slug = slugFromPath(window.location.pathname);
  let lastState = null;

  const rerender = () => {
    const lang = getLang();
    if (!lastState) return;
    if (lastState.type === 'ok') {
      const vm = viewModel(lastState.data, new Date());
      renderPublicView(root, vm, { lang, offlineSavedAt: lastState.offlineSavedAt });
      document.title = `${vm.header.name} — ${t('public.titleSuffix', {}, lang)}`;
    } else {
      renderStatusState(root, lastState.status, lang);
    }
  };

  onLangChange(rerender);

  if (!slug) {
    lastState = { type: 'status', status: 404 };
    rerender();
    return;
  }

  renderSkeleton(root);

  try {
    const res = await fetch(`/api/public/p/${encodeURIComponent(slug)}`, {
      headers: { Accept: 'application/json' },
    });
    if (res.status === 404) {
      lastState = { type: 'status', status: 404 };
      rerender();
      return;
    }
    if (res.status === 410) {
      lastState = { type: 'status', status: 410 };
      rerender();
      return;
    }
    if (!res.ok) {
      throw new Error(`HTTP ${res.status}`);
    }
    const data = await res.json();
    const activeSlug = typeof data?.slug === 'string' && data.slug ? data.slug : slug;
    const nextPath = canonicalPathForSlug(slug, activeSlug, window.location.search, window.location.hash);
    if (nextPath) {
      window.history.replaceState(null, '', nextPath);
      const canonicalUrl = `${window.location.origin}/p/${encodeURIComponent(activeSlug)}`;
      const canonicalEl = document.querySelector('link[rel="canonical"]');
      if (canonicalEl) canonicalEl.setAttribute('href', canonicalUrl);
      const ogUrlEl = document.querySelector('meta[property="og:url"]');
      if (ogUrlEl) ogUrlEl.setAttribute('content', canonicalUrl);
    }
    saveCache(activeSlug, data);
    lastState = { type: 'ok', data, offlineSavedAt: null };
    rerender();
  } catch {
    const cached = readCache(slug);
    if (cached) {
      lastState = { type: 'ok', data: cached.data, offlineSavedAt: cached.savedAt };
      rerender();
    } else {
      lastState = { type: 'status', status: 404 };
      rerender();
    }
  }
}

if (typeof document !== 'undefined' && document.getElementById('public-root')) {
  bootPublicPage();
}
