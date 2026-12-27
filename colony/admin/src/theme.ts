import { colors, fonts, radius } from "../../shared/theme";

const kebab = (name: string) => name.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`);

/** The shared colours as CSS variables, so the styles have one source. */
export function applyTheme(element: HTMLElement) {
  for (const [name, value] of Object.entries(colors)) {
    element.style.setProperty(`--${kebab(name)}`, value);
  }
  for (const [name, value] of Object.entries(radius)) {
    element.style.setProperty(`--radius-${name}`, `${value}px`);
  }
  element.style.setProperty("--font-heading", `"${fonts.heading}", "${fonts.body}", system-ui`);
  element.style.setProperty("--font-body", `"${fonts.body}", system-ui, sans-serif`);
}
