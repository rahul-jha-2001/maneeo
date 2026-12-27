import i18n from "../i18n";

const locale = () => (i18n.language === "hi" ? "hi-IN" : "en-IN");

export function formatTime(iso: string): string {
  return new Date(iso).toLocaleString(locale(), {
    day: "numeric",
    month: "short",
    hour: "numeric",
    minute: "2-digit",
  });
}

export function formatDate(iso: string): string {
  return new Date(iso).toLocaleDateString(locale(), { day: "numeric", month: "short" });
}

/** The phone's own calendar day, as YYYY-MM-DD. */
export function dayFromNow(days: number, now = new Date()): string {
  const day = new Date(now.getFullYear(), now.getMonth(), now.getDate() + days);
  const two = (n: number) => String(n).padStart(2, "0");
  return `${day.getFullYear()}-${two(day.getMonth() + 1)}-${two(day.getDate())}`;
}

/** "January 2027", from a month's first day. */
export function formatMonth(firstDay: string): string {
  return new Date(`${firstDay}T12:00:00`).toLocaleDateString(locale(), {
    month: "long",
    year: "numeric",
  });
}

/** Whole paise as rupees with Indian commas: ₹1,23,456.50. */
export function rupees(paise: number): string {
  const whole = String(Math.floor(paise / 100));
  const head = whole.slice(0, -3).replace(/\B(?=(\d{2})+$)/g, ",");
  const part = paise % 100 ? `.${String(paise % 100).padStart(2, "0")}` : "";
  return `₹${head ? `${head},` : ""}${whole.slice(-3)}${part}`;
}
