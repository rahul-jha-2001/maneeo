/**
 * Lowercase, NFKD-decompose, strip Latin combining diacritics, and collapse whitespace.
 * Keeps Devanagari matras intact so Hindi medicine searches stay accurate.
 */
export function normalize(s) {
  return String(s ?? '')
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim()
    .replace(/\s+/g, ' ');
}

/**
 * Filter medicine rows by name (brand or generic), strength, dosage form, and manufacturer.
 */
export function filterMedicines(items, query) {
  if (!Array.isArray(items)) {
    return [];
  }
  const q = normalize(query);
  if (!q) {
    return items;
  }
  const terms = q.split(' ');
  return items.filter((item) => {
    const haystack = normalize(
      [
        item?.brand_name ?? item?.name ?? '',
        item?.generic_name ?? '',
        item?.strength ?? '',
        item?.dosage_form ?? item?.form ?? '',
        item?.manufacturer ?? '',
      ].join(' ')
    );
    return terms.every((term) => haystack.includes(term));
  });
}

// How many medicines a list shows before "Show more", on the public page
// and in the shop's stock screen alike.
export const MEDICINE_PAGE_SIZE = 10;

export function paginate(items, page, size = MEDICINE_PAGE_SIZE) {
  const list = Array.isArray(items) ? items : [];
  const safePage = Math.max(0, Math.trunc(page || 0));
  const safeSize = Math.max(1, Math.trunc(size || MEDICINE_PAGE_SIZE));
  const start = safePage * safeSize;
  const end = start + safeSize;
  return {
    rows: list.slice(start, end),
    hasMore: end < list.length,
  };
}

export function debounce(fn, ms) {
  let timer = null;
  function debounced(...args) {
    if (timer !== null) {
      clearTimeout(timer);
    }
    timer = setTimeout(() => {
      timer = null;
      fn.apply(this, args);
    }, ms);
  }
  debounced.cancel = () => {
    if (timer !== null) {
      clearTimeout(timer);
      timer = null;
    }
  };
  return debounced;
}

/**
 * Wraps an async loader so only the newest call's result counts. Debounce
 * cuts the number of requests but not their order: a slow reply for "pa"
 * can land after the reply for "pan". Each call resolves to
 * { current: true, value } if no newer call has started since, otherwise
 * { current: false }. Errors from a stale call are dropped; the newest
 * call's error is thrown.
 */
export function latestOnly(fn) {
  let latest = 0;
  return async function latestCall(...args) {
    const mine = ++latest;
    try {
      const value = await fn.apply(this, args);
      return mine === latest ? { current: true, value } : { current: false };
    } catch (err) {
      if (mine === latest) throw err;
      return { current: false };
    }
  };
}
