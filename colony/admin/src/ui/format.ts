import i18n from "../i18n";

// The product is India only and the API does not send the society's timezone.
export const TIME_ZONE = "Asia/Kolkata";
const OFFSET = "+05:30";

const locale = () => (i18n.language === "hi" ? "hi-IN" : "en-IN");

export function formatDateTime(value: string): string {
  return new Intl.DateTimeFormat(locale(), {
    day: "numeric",
    month: "short",
    hour: "numeric",
    minute: "2-digit",
    timeZone: TIME_ZONE,
  }).format(new Date(value));
}

export function formatTime(value: string): string {
  return new Intl.DateTimeFormat(locale(), {
    hour: "numeric",
    minute: "2-digit",
    timeZone: TIME_ZONE,
  }).format(new Date(value));
}

export function formatDate(value: string): string {
  return new Intl.DateTimeFormat(locale(), {
    day: "numeric",
    month: "short",
    year: "numeric",
    timeZone: TIME_ZONE,
  }).format(new Date(value.length === 10 ? `${value}T12:00:00${OFFSET}` : value));
}

export function formatMonth(firstDay: string): string {
  return new Intl.DateTimeFormat(locale(), {
    month: "long",
    year: "numeric",
    timeZone: TIME_ZONE,
  }).format(new Date(`${firstDay}T12:00:00${OFFSET}`));
}

/** YYYY-MM-DD in the society's time zone. */
export function localDate(daysAgo = 0): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone: TIME_ZONE }).format(
    Date.now() - daysAgo * 86_400_000,
  );
}

export const startOfDay = (date: string) => `${date}T00:00:00${OFFSET}`;
export const endOfDay = (date: string) => `${date}T23:59:59.999${OFFSET}`;
/** A datetime-local value as an ISO time with offset. */
export const withOffset = (value: string) => `${value}:00${OFFSET}`;

/** An ISO time as a datetime-local value in the society's time zone. */
export function localDateTime(value: string): string {
  return new Intl.DateTimeFormat("sv-SE", {
    dateStyle: "short",
    timeStyle: "short",
    timeZone: TIME_ZONE,
  })
    .format(new Date(value))
    .replace(" ", "T");
}
