import { defineConfig } from "vitest/config";

// Separate from vite.config.ts: the React Router plugin is a build/dev
// pipeline and is not needed (nor wanted) for unit tests.
export default defineConfig({
  test: {
    environment: "jsdom",
    include: ["tests/**/*.test.{ts,tsx}"],
    setupFiles: ["tests/setup.ts"],
  },
});
