const { defineConfig } = require("eslint/config");
const expo = require("eslint-config-expo/flat");

module.exports = defineConfig([expo, { ignores: ["dist/*", ".expo/*"] },
  // Firebase and the dev login are loaded only when used.
  { rules: { "@typescript-eslint/no-require-imports": "off" } },]);
