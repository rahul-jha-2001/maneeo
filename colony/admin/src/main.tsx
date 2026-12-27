import "@fontsource/baloo-2/600.css";
import "@fontsource/baloo-2/700.css";
import "@fontsource/mukta/400.css";
import "@fontsource/mukta/500.css";
import "@fontsource/mukta/700.css";
import "./styles.css";

import { StrictMode } from "react";
import { createRoot } from "react-dom/client";

import { App } from "./App";
import { createAuthProvider } from "./auth/provider";
import { applyTheme } from "./theme";

applyTheme(document.documentElement);

const root = createRoot(document.getElementById("root") as HTMLElement);
void createAuthProvider().then(
  (auth) =>
    root.render(
      <StrictMode>
        <App auth={auth} />
      </StrictMode>,
    ),
  () => root.render(<p role="alert">The website is not set up. Check the Firebase settings.</p>),
);
