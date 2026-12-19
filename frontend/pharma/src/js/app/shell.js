import { el } from '../dom.js';
import { errorMessage } from '../errors.js';
import { getLang, onLangChange, setLang, t } from '../i18n.js';
import { createApi } from './api.js';
import { getCurrentUser, getIdToken, initAuth, isAuthConfigured, onUser, signOut } from './auth.js';
import { match, navigate, startRouter } from './router.js';
import * as homeScreen from './screens/home.js';
import * as shopScreen from './screens/shop.js';
import * as signinScreen from './screens/signin.js';

const PREMISES_KEY = 'maneeo-pharma-premises';
const PREFILL_KEY = 'maneeo-pharma-prefill';

const state = {
  session: null,
  premises: null,
  role: 'staff',
  returnTo: null,
  moreOpen: false,
};

function captureLandingPrefill() {
  const params = new URLSearchParams(window.location.search);
  const name = (params.get('name') || '').trim();
  const district = (params.get('district') || '').trim();
  if (name || district) {
    try {
      sessionStorage.setItem(PREFILL_KEY, JSON.stringify({ name, district }));
    } catch {
      // ignore
    }
    if (window.location.pathname === '/app/' || window.location.pathname === '/app') {
      window.history.replaceState({}, '', '/app/');
    }
  }
}

function navIcon(kind) {
  const ns = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(ns, 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('class', 'icon');
  svg.setAttribute('aria-hidden', 'true');
  const map = {
    home: ['M3 10.5 12 3l9 7.5', 'M5 9.5V20h14V9.5'],
    stock: ['M4 7h16', 'M4 12h16', 'M4 17h10'],
    page: ['M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Z', 'M14 2v6h6'],
    more: ['M5 12h.01', 'M12 12h.01', 'M19 12h.01'],
  };
  for (const d of map[kind] || []) {
    const p = document.createElementNS(ns, 'path');
    p.setAttribute('d', d);
    svg.appendChild(p);
  }
  return svg;
}

const api = createApi({
  getToken: (force = false) => getIdToken(force),
  onSignedOut: (loc) => {
    state.session = null;
    state.premises = null;
    if (loc && !loc.startsWith('/app/signin')) {
      state.returnTo = loc;
    }
    navigate('/app/signin', { replace: true });
  },
});

function isOwner() {
  return state.role === 'owner';
}

async function loadSession(selectPremisesId = null) {
  const session = await api.post('/api/auth/session', {});
  state.session = session;
  const list = Array.isArray(session?.premises) ? session.premises : [];
  if (list.length === 0) {
    state.premises = null;
    state.role = 'owner';
    return;
  }
  let wantedId = selectPremisesId;
  if (!wantedId) {
    try {
      wantedId = localStorage.getItem(PREMISES_KEY);
    } catch {
      wantedId = null;
    }
  }
  const chosen = list.find((p) => p.id === wantedId) || list[0];
  state.role = chosen.role;
  try {
    localStorage.setItem(PREMISES_KEY, chosen.id);
  } catch {
    // ignore
  }
  state.premises = await api.get(`/api/premises/${chosen.id}`);
}

async function refreshPremises() {
  if (!state.premises?.id) return null;
  state.premises = await api.get(`/api/premises/${state.premises.id}`);
  return state.premises;
}

async function loadScreenModule(name) {
  switch (name) {
    case 'home':
      return homeScreen;
    case 'signin':
      return signinScreen;
    case 'shop':
      return shopScreen;
    case 'licences':
      return import('./screens/licences.js');
    case 'pharmacists':
      return import('./screens/pharmacists.js');
    case 'stock':
      return import('./screens/stock.js');
    case 'medicine':
      return import('./screens/medicine.js');
    case 'import':
      return import('./screens/import.js');
    case 'importJob':
      return import('./screens/importJob.js');
    case 'prices':
      return import('./screens/prices.js');
    case 'publish':
      return import('./screens/publish.js');
    case 'sign':
      return import('./screens/sign.js');
    case 'staff':
      return import('./screens/staff.js');
    case 'settings':
      return import('./screens/settings.js');
    default:
      return null;
  }
}

function buildMoreMenu(lang, closeFn) {
  const items = [
    { href: '/app/licences', label: t('nav.licences', {}, lang) },
    { href: '/app/pharmacists', label: t('nav.pharmacists', {}, lang) },
    { href: '/app/prices', label: t('nav.prices', {}, lang) },
    { href: '/app/sign', label: t('nav.sign', {}, lang) },
    { href: '/app/shop', label: t('nav.shop', {}, lang) },
  ];
  if (isOwner()) {
    items.push({ href: '/app/staff', label: t('nav.staff', {}, lang) });
  }
  items.push({ href: '/app/settings', label: t('nav.settings', {}, lang) });

  const list = el('ul', { class: 'more-list' });
  for (const item of items) {
    const a = el(
      'a',
      {
        class: 'more-list__link',
        href: item.href,
        'data-link': '',
        onClick: () => closeFn(),
      },
      item.label
    );
    list.appendChild(el('li', {}, a));
  }

  const langRow = el(
    'div',
    { class: 'more-footer' },
    el(
      'div',
      { class: 'lang-toggle', role: 'group', 'aria-label': t('a11y.language', {}, lang) },
      el(
        'button',
        {
          type: 'button',
          'aria-pressed': lang === 'en' ? 'true' : 'false',
          onClick: () => setLang('en'),
        },
        'EN'
      ),
      el(
        'button',
        {
          type: 'button',
          'aria-pressed': lang === 'hi' ? 'true' : 'false',
          lang: 'hi', onClick: () => setLang('hi'),
        },
        'हिं'
      )
    ),
    el(
      'button',
      {
        type: 'button',
        class: 'btn btn-ghost btn-sm',
        onClick: async () => {
          closeFn();
          await signOut();
          state.session = null;
          state.premises = null;
          navigate('/app/signin', { replace: true });
        },
      },
      t('common.signOut', {}, lang)
    )
  );

  return el('div', { class: 'more-menu' }, list, langRow);
}

function buildShellLayout(activeRoute, lang) {
  const layout = el('div', { class: 'app-layout' });
  const sidebar = el('aside', { class: 'app-rail', 'aria-label': t('a11y.primaryNav', {}, lang) });

  sidebar.appendChild(
    el(
      'a',
      { class: 'pharma-brand app-rail__brand', href: '/app/', 'data-link': '' },
      el('img', { class: 'pharma-brand__mark', src: '/icon.svg', alt: '', width: 28, height: 28 }),
      el('span', {}, t('brand.name', {}, lang))
    )
  );

  if (state.session?.premises?.length > 1 && state.premises) {
    const switcher = el('select', {
      class: 'select app-switcher',
      'aria-label': t('a11y.selectPharmacy', {}, lang),
      onChange: async (e) => {
        const nextId = e.target.value;
        await loadSession(nextId);
        renderCurrentRoute();
      },
    });
    for (const p of state.session.premises) {
      switcher.appendChild(el('option', { value: p.id, selected: p.id === state.premises.id }, p.name));
    }
    sidebar.appendChild(switcher);
  }

  const primaryItems = [
    { key: 'home', href: '/app/', label: t('nav.home', {}, lang), icon: 'home', active: activeRoute === 'home' },
    {
      key: 'stock',
      href: '/app/stock',
      label: t('nav.stock', {}, lang),
      icon: 'stock',
      active: ['stock', 'medicine', 'import', 'importJob'].includes(activeRoute),
    },
    {
      key: 'page',
      href: '/app/publish',
      label: t('nav.page', {}, lang),
      icon: 'page',
      active: activeRoute === 'publish',
    },
  ];

  const railNav = el('nav', { class: 'app-rail__nav' });
  for (const item of primaryItems) {
    railNav.appendChild(
      el(
        'a',
        {
          class: `rail-link ${item.active ? 'is-active' : ''}`,
          href: item.href,
          'data-link': '',
          'aria-current': item.active ? 'page' : null,
        },
        navIcon(item.icon),
        el('span', {}, item.label)
      )
    );
  }

  const secondaryItems = [
    { route: 'licences', href: '/app/licences', label: t('nav.licences', {}, lang) },
    { route: 'pharmacists', href: '/app/pharmacists', label: t('nav.pharmacists', {}, lang) },
    { route: 'prices', href: '/app/prices', label: t('nav.prices', {}, lang) },
    { route: 'sign', href: '/app/sign', label: t('nav.sign', {}, lang) },
    ...(isOwner() ? [{ route: 'staff', href: '/app/staff', label: t('nav.staff', {}, lang) }] : []),
    { route: 'settings', href: '/app/settings', label: t('nav.settings', {}, lang) },
  ];
  const secGroup = el('div', { class: 'app-rail__secondary' });
  for (const item of secondaryItems) {
    secGroup.appendChild(
      el(
        'a',
        {
          class: `rail-link rail-link--sub ${activeRoute === item.route ? 'is-active' : ''}`,
          href: item.href,
          'data-link': '',
          'aria-current': activeRoute === item.route ? 'page' : null,
        },
        item.label
      )
    );
  }
  railNav.appendChild(secGroup);
  sidebar.appendChild(railNav);

  const railFoot = el(
    'div',
    { class: 'app-rail__foot' },
    el(
      'div',
      { class: 'lang-toggle', role: 'group', 'aria-label': t('a11y.language', {}, lang) },
      el('button', { type: 'button', 'aria-pressed': lang === 'en' ? 'true' : 'false', onClick: () => setLang('en') }, 'EN'),
      el('button', { type: 'button', 'aria-pressed': lang === 'hi' ? 'true' : 'false', lang: 'hi', onClick: () => setLang('hi') }, 'हिं')
    ),
    el(
      'button',
      {
        type: 'button',
        class: 'btn btn-ghost btn-sm',
        onClick: async () => {
          await signOut();
          state.session = null;
          state.premises = null;
          navigate('/app/signin', { replace: true });
        },
      },
      t('common.signOut', {}, lang)
    )
  );
  sidebar.appendChild(railFoot);

  const main = el('main', { id: 'app-main', class: 'app-main' });

  // Mobile bottom bar + More drawer
  const moreDialog = el('dialog', { class: 'app-dialog more-dialog', 'aria-label': t('nav.more', {}, lang) });
  const closeMore = () => {
    if (moreDialog.open) moreDialog.close();
  };
  moreDialog.appendChild(
    el(
      'div',
      { class: 'more-dialog__head' },
      el('strong', {}, t('nav.more', {}, lang)),
      el('button', { type: 'button', class: 'btn btn-ghost btn-sm', onClick: closeMore }, t('common.close', {}, lang))
    )
  );
  moreDialog.appendChild(buildMoreMenu(lang, closeMore));

  const bottomNav = el('nav', { class: 'app-bottom-bar', 'aria-label': t('a11y.primaryNav', {}, lang) });
  for (const item of primaryItems) {
    bottomNav.appendChild(
      el(
        'a',
        {
          class: `bottom-tab ${item.active ? 'is-active' : ''}`,
          href: item.href,
          'data-link': '',
          'aria-current': item.active ? 'page' : null,
        },
        navIcon(item.icon),
        el('span', {}, item.label)
      )
    );
  }
  const moreBtn = el(
    'button',
    {
      type: 'button',
      class: 'bottom-tab',
      onClick: () => {
        if (!moreDialog.open) moreDialog.showModal();
      },
    },
    navIcon('more'),
    el('span', {}, t('nav.more', {}, lang))
  );
  bottomNav.appendChild(moreBtn);

  layout.appendChild(sidebar);
  layout.appendChild(main);
  layout.appendChild(bottomNav);
  layout.appendChild(moreDialog);

  return { layout, main };
}

let renderSeq = 0;

async function renderCurrentRoute() {
  const seq = ++renderSeq;
  const root = document.getElementById('app-root');
  if (!root) return;

  const lang = getLang();
  document.documentElement.lang = lang;

  const route = match(window.location.pathname);

  if (!isAuthConfigured()) {
    await signinScreen.render(root, { navigate });
    return;
  }

  const user = getCurrentUser();
  if (!user) {
    if (route.name !== 'signin') {
      state.returnTo = window.location.pathname + window.location.search;
      navigate('/app/signin', { replace: true });
      return;
    }
    await signinScreen.render(root, {
      navigate,
      onSignedIn: async () => {
        await loadSession();
        const dest = state.premises ? state.returnTo || '/app/' : '/app/shop';
        state.returnTo = null;
        navigate(dest, { replace: true });
      },
    });
    return;
  }

  if (!state.session) {
    try {
      await loadSession();
    } catch (err) {
      root.textContent = '';
      root.appendChild(
        el(
          'div',
          { class: 'wrap not-found-page' },
          el('div', { class: 'banner banner--error', role: 'alert' }, errorMessage(err, lang))
        )
      );
      return;
    }
  }
  if (seq !== renderSeq) return;

  if (route.name === 'signin') {
    const dest = state.premises ? state.returnTo || '/app/' : '/app/shop';
    state.returnTo = null;
    navigate(dest, { replace: true });
    return;
  }

  if (!state.premises && route.name !== 'shop') {
    navigate('/app/shop', { replace: true });
    return;
  }

  const ctx = {
    api,
    session: state.session,
    premises: state.premises,
    role: state.role,
    params: route.params,
    isOwner,
    navigate,
    setPremises: (p) => {
      state.premises = p;
    },
    refreshSession: loadSession,
    refreshPremises,
    createMode: !state.premises,
    signOut: async () => {
      await signOut();
      state.session = null;
      state.premises = null;
      navigate('/app/signin', { replace: true });
    },
  };

  root.textContent = '';
  if (!state.premises) {
    const solo = el('main', { id: 'app-main', class: 'wrap app-solo' });
    root.appendChild(solo);
    await shopScreen.render(solo, ctx);
    return;
  }

  const { layout, main } = buildShellLayout(route.name, lang);
  root.appendChild(layout);

  if (route.name === 'notFound') {
    main.appendChild(
      el(
        'div',
        { class: 'app-screen card' },
        el('h1', {}, t('nav.notFound', {}, lang)),
        el('a', { class: 'btn btn-primary', href: '/app/', 'data-link': '' }, t('nav.home', {}, lang))
      )
    );
    return;
  }

  try {
    const mod = await loadScreenModule(route.name);
    if (seq !== renderSeq) return;
    if (mod && typeof mod.render === 'function') {
      await mod.render(main, ctx);
    } else {
      main.appendChild(el('div', { class: 'card' }, t('nav.screenUnavailable', {}, lang)));
    }
  } catch (err) {
    if (seq !== renderSeq) return;
    main.textContent = '';
    main.appendChild(el('div', { class: 'banner banner--error', role: 'alert' }, errorMessage(err, lang)));
  }
}

async function boot() {
  captureLandingPrefill();
  document.documentElement.lang = getLang();
  await initAuth();

  onLangChange(() => {
    renderCurrentRoute();
  });

  onUser((u) => {
    if (!u) {
      state.session = null;
      state.premises = null;
    }
  });

  startRouter(() => {
    renderCurrentRoute();
  });
  await renderCurrentRoute();
}

boot();
