export interface AuthProvider {
  /** Calls back with whether somebody is logged in, now and on every change. */
  watch(onChange: (loggedIn: boolean) => void): () => void;
  /** Sends the code. Returns how to confirm it, or null when no code is needed. */
  sendCode(phone: string): Promise<((code: string) => Promise<void>) | null>;
  getToken(): Promise<string | null>;
  logout(): Promise<void>;
}
