// Indian PIN codes: six digits, starting 1-9.

// What the PIN code field may hold: ASCII digits only, at most six.
export function sixDigitPincode(raw) {
  return String(raw || '').replace(/\D/g, '').slice(0, 6);
}

// Keeps a PIN code input at six ASCII digits as the user types or pastes.
export function limitToSixDigits(input) {
  input.addEventListener('input', () => {
    const clean = sixDigitPincode(input.value);
    if (clean !== input.value) input.value = clean;
  });
}

// An optional PIN code field's value for the API: blank saves as null,
// a valid 6-digit PIN starting 1-9 as that string, anything else is refused.
export function pincodeValue(raw) {
  const trimmed = String(raw || '').trim();
  if (!trimmed) return { ok: true, value: null };
  return /^[1-9][0-9]{5}$/.test(trimmed) ? { ok: true, value: trimmed } : { ok: false };
}
