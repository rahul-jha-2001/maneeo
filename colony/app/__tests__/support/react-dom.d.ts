// The package ships no types and only one function of it is used, in a test.
declare module "react-dom/server" {
  export function renderToStaticMarkup(node: import("react").ReactNode): string;
}
