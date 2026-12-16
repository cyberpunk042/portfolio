import { reactRouter } from "@react-router/dev/vite";
import { defineConfig } from "vite";
import { BASE_PATH } from "./site.config.ts";

export default defineConfig({
  base: BASE_PATH,
  plugins: [reactRouter()],
  build: {
    // Source maps are useful but would publish full sources to Pages; keep off.
    sourcemap: false,
  },
});
