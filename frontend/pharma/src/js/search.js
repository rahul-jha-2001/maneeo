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

export function paginate(items, page, size = 50) {
  const list = Array.isArray(items) ? items : [];
  const safePage = Math.max(0, Math.trunc(page || 0));
  const safeSize = Math.max(1, Math.trunc(size || 50));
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
