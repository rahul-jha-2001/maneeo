// Indian mobile numbers: ten digits, starting 6-9, sent to Firebase as +91.

// What the sign-in field may hold: digits only, at most ten. A pasted
// "+91 98765 43210" or "098765 43210" loses its prefix first, so pasting
// a full number still gives the right ten digits.
export function tenDigitPhone(raw) {
  let digits = String(raw || '').replace(/\D/g, '');
  if (digits.length > 10) {
    if (digits.startsWith('91') && digits.length === 12) digits = digits.slice(2);
    else if (digits.startsWith('0') && digits.length === 11) digits = digits.slice(1);
  }
  return digits.slice(0, 10);
}

export function normalizeIndianPhone(raw) {
  const digits = tenDigitPhone(raw);
  if (digits.length === 10 && /^[6-9]/.test(digits)) {
    return { digits, e164: `+91${digits}` };
  }
  return null;
}
