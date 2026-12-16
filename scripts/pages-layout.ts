/**
 * Normalises React Router's static output for GitHub Pages project sites.
 *
 * React Router (ssr:false + prerender + basename "/portfolio/") produces:
 *   build/client/assets/...                  (URLs: /portfolio/assets/...)
 *   build/client/portfolio/index.html, ...   (prerendered pages)
 *   build/client/index.html  or  __spa-fallback.html   (SPA fallback)
 *
 * Pages publishes the artifact root at https://<owner>.github.io/<repo>/, so
 * the prerendered tree must be the root. This function:
 *   1. turns the SPA fallback into 404.html,
 *   2. moves build/client/<base>/* up to build/client/,
 *   3. removes the now-empty <base> directory,
 *   4. drops Vite's build manifest (.vite/), which the site never requests.
 * With BASE_PATH "/" only step 1 applies.
 */
import { existsSync } from "node:fs";
import { readdir, rename, rm, rmdir } from "node:fs/promises";
import path from "node:path";

export async function relocateForPages(
  clientDir: string,
  basePath: string,
): Promise<void> {
  const base = basePath.replace(/^\/|\/$/g, "");
  const nested = base ? path.join(clientDir, base) : null;
  const explicitFallback = path.join(clientDir, "__spa-fallback.html");
  const rootIndex = path.join(clientDir, "index.html");
  const notFound = path.join(clientDir, "404.html");

  if (existsSync(explicitFallback)) {
    await rename(explicitFallback, notFound);
  } else if (nested && existsSync(rootIndex)) {
    // "/" was prerendered under <base>/, so React Router treated the root
    // index.html slot as free and wrote the fallback there.
    await rename(rootIndex, notFound);
  } else {
    throw new Error(
      "pages-layout: SPA fallback HTML not found; cannot create 404.html",
    );
  }

  if (nested) {
    if (!existsSync(nested)) {
      throw new Error(`pages-layout: expected prerendered output in ${nested}`);
    }
    for (const entry of await readdir(nested)) {
      const target = path.join(clientDir, entry);
      if (existsSync(target)) {
        throw new Error(`pages-layout: refusing to overwrite ${target}`);
      }
      await rename(path.join(nested, entry), target);
    }
    await rmdir(nested); // fails loudly if anything was left behind
  }

  await rm(path.join(clientDir, ".vite"), { recursive: true, force: true });
}
