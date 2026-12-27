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
