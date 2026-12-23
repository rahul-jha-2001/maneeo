// Dates typed as DD-MM-YYYY. A native date input only opens a calendar on
// Android, which makes a licence expiry years away slow to reach, so date
// fields are plain text with the dashes filled in as the user types.

export const DATE_PLACEHOLDER = 'DD-MM-YYYY';

// What a date field may show. Typed digits get dashes after the day and
// month. A day or month of one digit followed by a separator ("1/4/2024"
// pasted, or "1/" typed key by key) is padded to two digits first.
export function typedDate(raw) {
  const parts = String(raw || '').trim().split(/\s*[-/.\s]\s*/);
  const last = parts.length - 1;
  const digits = parts
    .map((part, i) => (i < last && i < 2 && /^\d$/.test(part) ? `0${part}` : part))
    .join('')
    .replace(/\D/g, '')
    .slice(0, 8);
  let out = digits.slice(0, 2);
  if (digits.length > 2) out += `-${digits.slice(2, 4)}`;
  if (digits.length > 4) out += `-${digits.slice(4)}`;
  return out;
}

// An optional date field's value for the API: blank saves as null, a real
// calendar date as YYYY-MM-DD, anything else is refused.
export function dateValue(raw) {
  if (!String(raw || '').trim()) return { ok: true, value: null };
  const match = /^(\d{2})-(\d{2})-(\d{4})$/.exec(typedDate(raw));
  if (!match) return { ok: false };
  const [, dd, mm, yyyy] = match;
  const day = Number(dd);
  const month = Number(mm);
  const year = Number(yyyy);
  if (year < 1900 || year > 2100) return { ok: false };
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) {
    return { ok: false };
  }
  return { ok: true, value: `${yyyy}-${mm}-${dd}` };
}

// A saved YYYY-MM-DD date as the field shows it.
export function isoToTyped(iso) {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(iso || ''));
  return match ? `${match[3]}-${match[2]}-${match[1]}` : '';
}

// Keeps a date input formatted as the user types or pastes. No maxlength:
// it would cut a pasted "01 / 04 / 2024" before it could be cleaned.
export function limitToTypedDate(input) {
  input.addEventListener('input', () => {
    const clean = typedDate(input.value);
    if (clean !== input.value) input.value = clean;
  });
}

// Attributes for a typed date input; spread into el('input', ...).
export function dateInputAttrs(id, iso) {
  return {
    id,
    type: 'text',
    inputmode: 'numeric',
    autocomplete: 'off',
    placeholder: DATE_PLACEHOLDER,
    class: 'input tabular',
    value: isoToTyped(iso),
  };
}
