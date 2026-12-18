/**
 * Post-build verification of build/client before it is published.
 * Fails (exit 1) on the first class of problem it finds and prints them all.
 *
 *   node scripts/verify-build.ts
 *
 * Checks:
 *   1. Every prerender path has an index.html (deep links return 200 on Pages).
 *   2. 404.html exists (SPA fallback for unknown URLs).
 *   3. Every HTML file carries a CSP whose script hashes exactly match its
 *      inline scripts, and the policy forbids 'unsafe-inline' / 'unsafe-eval'.
 *   4. No source maps, build metadata or server-only modules were published.
 *   5. Asset URLs are rooted at the configured base path.
 *   6. No page uses the same id twice (a link to it would land on the first).
 *   7. Every link to a fragment, on the same page or another page of the
 *      site, lands on an id that page has.
 */
import { existsSync } from "node:fs";
import { readdir, readFile } from "node:fs/promises";
import path from "node:path";
import { prerenderPaths } from "../app/routes.manifest.ts";
import { BASE_PATH } from "../site.config.ts";
import {
  buildPolicy,
  inlineScriptHashes,
  listHtmlFiles,
  policyFromHtml,
} from "./csp.ts";

const CLIENT = path.resolve("build/client");
const problems: string[] = [];

function htmlFileFor(appPath: string): string {
  return appPath === "/"
    ? path.join(CLIENT, "index.html")
    : path.join(CLIENT, appPath, "index.html");
}

if (!existsSync(CLIENT)) {
  console.error(
    `verify-build: ${CLIENT} does not exist. Run "npm run build" first.`,
  );
  process.exit(1);
}

// 1. Prerender coverage
for (const p of prerenderPaths) {
  if (!existsSync(htmlFileFor(p)))
    problems.push(`missing prerendered page for ${p}`);
}

// 2. SPA fallback
if (!existsSync(path.join(CLIENT, "404.html")))
  problems.push("missing 404.html");

// 2b. Open Graph card and sitemap (both referenced by the site / search engines)
if (!existsSync(path.join(CLIENT, "og-image.png")))
  problems.push("missing og-image.png (Open Graph card)");
if (!existsSync(path.join(CLIENT, "sitemap.xml")))
  problems.push("missing sitemap.xml");

// 3. CSP integrity
const htmlFiles = await listHtmlFiles(CLIENT);
for (const file of htmlFiles) {
  const rel = path.relative(CLIENT, file);
  const html = await readFile(file, "utf8");
  const policy = policyFromHtml(html);
  if (!policy) {
    problems.push(`${rel}: no Content-Security-Policy meta tag`);
    continue;
  }
  if (/unsafe-(inline|eval)/.test(policy))
    problems.push(`${rel}: policy allows unsafe-inline/unsafe-eval`);
  const withoutMeta = html.replace(
    /<meta http-equiv="Content-Security-Policy"[^>]*>/i,
    "",
  );
  const expected = buildPolicy(inlineScriptHashes(withoutMeta));
  if (policy !== expected)
    problems.push(`${rel}: CSP does not match the page's inline scripts`);
  const metaIndex = html.search(/<meta http-equiv="Content-Security-Policy"/i);
  const firstScript = html.search(/<script/i);
  if (firstScript !== -1 && metaIndex > firstScript)
    problems.push(`${rel}: CSP meta appears after a script`);
  // 5. Base path
  for (const m of html.matchAll(/(?:src|href)="(\/[^"]*)"/g)) {
    const url = m[1] ?? "";
    if (!url.startsWith(BASE_PATH))
      problems.push(`${rel}: root-relative URL outside base path: ${url}`);
  }
}

// 6 and 7. Ids and the links to them. Only real attributes count: in the
// inline hydration data quotes are escaped (id=\"…\"), and code shown on the
// page is HTML-escaped (id=&quot;…), so neither matches.
const idsByPage = new Map<string, string[]>();
let fragmentLinks = 0;
for (const file of htmlFiles) {
  const html = await readFile(file, "utf8");
  idsByPage.set(
    file,
    [...html.matchAll(/\sid="([^"]+)"/g)].map((m) => m[1] ?? ""),
  );
}
for (const [file, ids] of idsByPage) {
  const rel = path.relative(CLIENT, file);
  const seen = new Set<string>();
  const repeated = new Set<string>();
  for (const id of ids) {
    if (seen.has(id)) repeated.add(id);
    seen.add(id);
  }
  for (const id of repeated)
    problems.push(`${rel}: id "${id}" is used more than once`);
  const html = await readFile(file, "utf8");
  for (const m of html.matchAll(/\shref="([^"]*#[^"]+)"/g)) {
    const href = m[1] ?? "";
    const [target = "", fragment = ""] = href.split("#");
    let page = file;
    if (target !== "") {
      if (!target.startsWith(BASE_PATH)) continue; // another site
      const appPath = target.slice(BASE_PATH.length - 1).replace(/\/$/, "");
      page = htmlFileFor(appPath === "" ? "/" : appPath);
    }
    fragmentLinks += 1;
    const targetIds = idsByPage.get(page);
    if (!targetIds) problems.push(`${rel}: ${href} points to a missing page`);
    else if (!targetIds.includes(decodeURIComponent(fragment)))
      problems.push(`${rel}: ${href} lands on no element`);
  }
}

// 4. Leaks
const all = await readdir(CLIENT, { recursive: true });
for (const f of all) {
  if (f.endsWith(".map")) problems.push(`source map published: ${f}`);
  if (/\.server\./.test(f)) problems.push(`server-only module published: ${f}`);
  if (f.startsWith(".vite")) problems.push(`build metadata published: ${f}`);
}

if (problems.length > 0) {
  console.error(
    `verify-build: ${problems.length} problem(s)\n  - ${problems.join("\n  - ")}`,
  );
  process.exit(1);
}
console.log(
  `verify-build: OK — ${prerenderPaths.length} prerendered routes, ${htmlFiles.length} HTML files with hashed CSP and unique ids, ${fragmentLinks} fragment links resolved, base ${BASE_PATH}`,
);
