module.exports = {
  preset: "jest-expo",
  testMatch: ["<rootDir>/__tests__/**/*.test.ts?(x)"],
  moduleNameMapper: {
    // Icons are never read out, so tests see only the words.
    "^@expo/vector-icons/.*$": "<rootDir>/__tests__/support/icon.ts",
    "^@shared/(.*)$": "<rootDir>/../shared/$1",
  },
};
