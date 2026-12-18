import { defineConfig } from "@playwright/test";

/**
 * Smoke tests run against the production build served by scripts/preview.ts
 * (GitHub Pages emulation). The webServer starts the server after the build
 * and stops it afterwards; CI runs `npm run build` first (see ci.yml).
 */
const PORT = Number(process.env.PLAYWRIGHT_PORT ?? 4173);

export default defineConfig({
  testDir: "./tests/smoke",
  timeout: 30_000,
  expect: { timeout: 5_000 },
  fullyParallel: true,
  workers: process.env.CI ? 2 : "50%",
  retries: 0,
  reporter: process.env.CI ? "github" : "list",
  use: {
    baseURL: `http://127.0.0.1:${PORT}`,
    headless: true,
  },
  webServer: {
    command: `node scripts/preview.ts ${PORT}`,
    url: `http://127.0.0.1:${PORT}/portfolio/`,
    reuseExistingServer: !process.env.CI,
    timeout: 30_000,
  },
});
