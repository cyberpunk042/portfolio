import path from "node:path";
import type { Config } from "@react-router/dev/config";
import { BASE_PATH } from "./site.config.ts";
import { prerenderPaths } from "./app/routes.manifest.ts";
import { fragmentPaths } from "./app/catalog/example-files.ts";
import { applyContentSecurityPolicy } from "./scripts/csp.ts";
import { dropFragmentData } from "./scripts/fragments.ts";
import { relocateForPages } from "./scripts/pages-layout.ts";
import { writeSitemap } from "./scripts/sitemap.ts";

/**
 * Static hosting on GitHub Pages: no runtime server.
 *
 * - `ssr: false` + `prerender` → every known route is rendered to its own
 *   `index.html` at build time (HTTP 200 on deep links, real HTML for crawlers),
 *   then hydrates into a client-side SPA.
 * - React Router also emits a SPA fallback (root route only). GitHub Pages
 *   serves `404.html` for unknown paths, so the fallback becomes 404.html:
 *   unknown URLs still boot the app and render the in-app 404 route.
 * - With a basename, prerendered pages are written under build/client/<base>/
 *   while assets stay at build/client/assets. Pages serves the artifact root
 *   AT <base>, so buildEnd flattens the layout (see scripts/pages-layout.ts).
 * - Each catalogue file's highlighted code is also prerendered, as a static
 *   fragment the Files section fetches when the reader opens that file
 *   (app/routes/catalog-file.ts); React Router's unused .data copies of
 *   those fragments are removed.
 * - Finally every HTML page gets a hash-based Content Security Policy.
 */
export default {
  ssr: false,
  basename: BASE_PATH,
  async prerender() {
    return [...prerenderPaths, ...(await fragmentPaths())];
  },
  async buildEnd({ reactRouterConfig }) {
    const client = path.join(reactRouterConfig.buildDirectory, "client");
    await relocateForPages(client, BASE_PATH);
    await dropFragmentData(client);
    await writeSitemap(client);
    await applyContentSecurityPolicy(client);
  },
} satisfies Config;
