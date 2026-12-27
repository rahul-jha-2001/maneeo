/** How someone proves their phone number. The rest of the app knows only this. */
export type AuthProvider = {
  /** False when the phone number alone logs in. */
  needsCode: boolean;
  /** Whether someone is still logged in from before. */
  restore: () => Promise<boolean>;
  /** ``phone`` is +91XXXXXXXXXX. */
  sendCode: (phone: string) => Promise<void>;
  confirm: (code: string) => Promise<void>;
  getToken: () => Promise<string | null>;
  signOut: () => Promise<void>;
  /** Removes the login itself, after the server has removed the account. */
  deleteLogin: () => Promise<void>;
};

export function toIndianPhone(input: string): string | null {
  let digits = input.replace(/\D/g, "");
  if (digits.length === 12 && digits.startsWith("91")) digits = digits.slice(2);
  if (digits.length === 11 && digits.startsWith("0")) digits = digits.slice(1);
  return digits.length === 10 ? `+91${digits}` : null;
}
