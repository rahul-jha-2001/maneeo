/**
 * Pure import-job action rules and integer-only money parsing.
 * No DOM dependency so node --test can import directly.
 */

/**
 * Determine confirm eligibility for a backend ImportPreviewResponse / ImportJobResponse.
 * @param {object} job
 * @returns {{ canConfirm: boolean, needsSecondConfirm: boolean, reason: string | null }}
 */
export function importActions(job) {
  if (!job || typeof job !== 'object') {
    return { canConfirm: false, needsSecondConfirm: false, reason: 'missing_job' };
  }
  const status = job.status ?? 'previewed';
  if (status === 'applied') {
    return { canConfirm: false, needsSecondConfirm: false, reason: 'already_applied' };
  }
  if (status !== 'previewed') {
    return { canConfirm: false, needsSecondConfirm: false, reason: 'not_previewed' };
  }
  const errorCount = Number(job.error_count ?? (Array.isArray(job.errors) ? job.errors.length : 0));
  if (errorCount > 0) {
    return { canConfirm: false, needsSecondConfirm: false, reason: 'has_errors' };
  }
  const unlisted = Number(job.unlisted_count ?? 0);
  const needsSecondConfirm = job.mode === 'full_replace' && unlisted > 0;
  return {
    canConfirm: true,
    needsSecondConfirm,
    reason: null,
  };
}

/**
 * Parse a decimal rupees input string (e.g. "1,234.50") to integer paise using integer math only.
 * Returns null for empty input, or NaN for invalid strings.
 */
export function parseRupeesToPaise(raw) {
  const cleaned = String(raw ?? '')
    .replace(/[₹,\s]/g, '')
    .trim();
  if (!cleaned) {
    return null;
  }
  const match = cleaned.match(/^(\d+)(?:\.(\d{0,2}))?$/);
  if (!match) {
    return Number.NaN;
  }
  const rupees = Number.parseInt(match[1], 10);
  const frac = (match[2] || '').padEnd(2, '0');
  const paise = Number.parseInt(frac, 10);
  return rupees * 100 + paise;
}

/**
 * Format integer paise as an editable decimal rupees string without float division.
 */
export function paiseToInputStr(paise) {
  if (paise === null || paise === undefined) {
    return '';
  }
  const n = Math.trunc(Number(paise));
  if (!Number.isFinite(n) || n < 0) {
    return '';
  }
  const rem = n % 100;
  const rupees = (n - rem) / 100;
  return `${rupees}.${String(rem).padStart(2, '0')}`;
}

/**
 * Lightweight RFC-4180 CSV parser for showing the first N preview rows locally.
 */
export function parseCsvPreview(text, maxRows = 12) {
  const rows = [];
  let row = [];
  let field = '';
  let inQuotes = false;
  const src = String(text || '').replace(/^\uFEFF/, '');

  for (let i = 0; i < src.length; i += 1) {
    const ch = src[i];
    if (inQuotes) {
      if (ch === '"') {
        if (src[i + 1] === '"') {
          field += '"';
          i += 1;
        } else {
          inQuotes = false;
        }
      } else {
        field += ch;
      }
    } else if (ch === '"') {
      inQuotes = true;
    } else if (ch === ',') {
      row.push(field.trim());
      field = '';
    } else if (ch === '\r' || ch === '\n') {
      if (ch === '\r' && src[i + 1] === '\n') i += 1;
      row.push(field.trim());
      if (row.some((cell) => cell !== '')) {
        rows.push(row);
        if (rows.length >= maxRows) return rows;
      }
      row = [];
      field = '';
    } else {
      field += ch;
    }
  }
  row.push(field.trim());
  if (row.some((cell) => cell !== '')) {
    rows.push(row);
  }
  return rows;
}
