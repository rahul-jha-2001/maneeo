module.exports = {
  preset: "jest-expo",
  testMatch: ["<rootDir>/__tests__/**/*.test.ts?(x)"],
  moduleNameMapper: { "^@shared/(.*)$": "<rootDir>/../shared/$1" },
};
