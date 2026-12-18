const STATIC_ROUTES = new Map([
  ['/app', 'home'],
  ['/app/', 'home'],
  ['/app/signin', 'signin'],
  ['/app/shop', 'shop'],
  ['/app/licences', 'licences'],
  ['/app/pharmacists', 'pharmacists'],
  ['/app/stock', 'stock'],
  ['/app/import', 'import'],
  ['/app/prices', 'prices'],
  ['/app/publish', 'publish'],
  ['/app/sign', 'sign'],
  ['/app/staff', 'staff'],
  ['/app/settings', 'settings'],
]);

/**
 * Pure route matcher for /app/* paths.
 */
export function match(pathname) {
  if (typeof pathname !== 'string') {
    return { name: 'notFound', params: {} };
  }
  const clean = pathname.length > 5 && pathname.endsWith('/') ? pathname.slice(0, -1) : pathname;
  const exact = STATIC_ROUTES.get(clean);
  if (exact) {
    return { name: exact, params: {} };
  }
  const med = clean.match(/^\/app\/stock\/([^/]+)$/);
  if (med) {
    return { name: 'medicine', params: { medicineId: decodeURIComponent(med[1]) } };
  }
  const job = clean.match(/^\/app\/import\/([^/]+)$/);
  if (job) {
    return { name: 'importJob', params: { jobId: decodeURIComponent(job[1]) } };
  }
  return { name: 'notFound', params: {} };
}

let routeListener = null;

export function navigate(path, { replace = false } = {}) {
  if (typeof window === 'undefined') return;
  const target = path.startsWith('/') ? path : `/app/${path}`;
  if (replace) {
    window.history.replaceState({}, '', target);
  } else if (window.location.pathname + window.location.search !== target) {
    window.history.pushState({}, '', target);
  }
  if (routeListener) {
    routeListener(match(window.location.pathname));
  }
}

export function startRouter(onRoute) {
  routeListener = onRoute;
  window.addEventListener('popstate', () => {
    onRoute(match(window.location.pathname));
  });
  document.addEventListener('click', (event) => {
    if (event.defaultPrevented || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) {
      return;
    }
    const anchor = event.target?.closest?.('a[data-link]');
    if (!anchor) return;
    const href = anchor.getAttribute('href');
    if (!href || !href.startsWith('/app')) return;
    event.preventDefault();
    navigate(href);
  });
}
