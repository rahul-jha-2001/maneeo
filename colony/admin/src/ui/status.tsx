import { useSyncExternalStore } from "react";

let message = "";
const listeners = new Set<() => void>();

/** What was just done, shown under the page heading until the next action or page. */
export function say(text: string) {
  message = text;
  listeners.forEach((listener) => listener());
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

/** Always in the page, so screen readers hear the words arrive. */
export function StatusLine() {
  const text = useSyncExternalStore(subscribe, () => message);
  return (
    <p className="said" role="status">
      {text}
    </p>
  );
}
