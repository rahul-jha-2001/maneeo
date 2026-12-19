const IN_FORMATTER = new Intl.NumberFormat('en-IN');
const MS_PER_DAY = 86_400_000;

/**
 * Format integer paise as Indian Rupees (e.g. 123450 -> "₹1,234.50").
 * Uses integer math only; never converts paise to float rupees.
 */
export function formatPaise(paise) {
  if (paise === null || paise === undefined) {
    return '—';
  }
  const n = Number(paise);
  if (!Number.isFinite(n)) {
    return '—';
  }
  const intPaise = Math.trunc(n);
  const sign = intPaise < 0 ? '-' : '';
  const abs = Math.abs(intPaise);
  const rem = abs % 100;
  const rupees = (abs - rem) / 100;
  const formattedRupees = IN_FORMATTER.format(rupees);
  const formattedPaise = String(rem).padStart(2, '0');
  return `${sign}₹${formattedRupees}.${formattedPaise}`;
}

/**
 * Format integer stock quantity. Null/undefined shows "—", never "0".
 */
export function formatQty(q) {
  if (q === null || q === undefined) {
    return '—';
  }
  const n = Number(q);
  if (!Number.isFinite(n)) {
    return '—';
  }
  return String(Math.trunc(n));
}

/**
 * Format ISO date/timestamp string in IST for English or Hindi display.
 */
export function formatDate(iso, lang = 'en') {
  if (!iso) {
    return '—';
  }
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) {
    return '—';
  }
  const locale = lang === 'hi' ? 'hi-IN' : 'en-GB';
  return new Intl.DateTimeFormat(locale, {
    day: 'numeric',
    // Hindi short months are clipped ("दिस॰"); its full names are short anyway.
    month: lang === 'hi' ? 'long' : 'short',
    year: 'numeric',
    timeZone: 'Asia/Kolkata',
  }).format(date);
}

/**
 * Whole days elapsed since `iso`, or null if missing/invalid.
 */
export function daysSince(iso, now = new Date()) {
  if (!iso) {
    return null;
  }
  const then = new Date(iso);
  if (Number.isNaN(then.getTime())) {
    return null;
  }
  const diffMs = now.getTime() - then.getTime();
  return Math.max(0, Math.floor(diffMs / MS_PER_DAY));
}

/**
 * True when `iso` is missing, invalid, or older than `days` (default 7 days).
 */
export function isStale(iso, now = new Date(), days = 7) {
  if (!iso) {
    return true;
  }
  const then = new Date(iso);
  if (Number.isNaN(then.getTime())) {
    return true;
  }
  return now.getTime() - then.getTime() > days * MS_PER_DAY;
}
