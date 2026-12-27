/** Indian mobile numbers as the backend accepts them: returns +91XXXXXXXXXX or null. */
export function normalizePhone(raw: string): string | null {
  let digits = raw.replace(/[\s\-().]+/g, "");
  if (digits.startsWith("+91")) digits = digits.slice(3);
  else if (digits.length === 12 && digits.startsWith("91")) digits = digits.slice(2);
  else if (digits.length === 11 && digits.startsWith("0")) digits = digits.slice(1);
  return /^\d{10}$/.test(digits) ? `+91${digits}` : null;
}

/** Search text goes into the address of a request, so phone numbers are never sent in it. */
export function looksLikePhone(text: string): boolean {
  return /\d{8,}/.test(text.replace(/[\s\-().+]+/g, ""));
}
