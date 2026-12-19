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
 *   8. Catalogue code fragments (docs/catalog/file-delivery-design.md):
 *      exactly one per listed file, every file entry on a page points to
 *      one, and none has React Router's unused .data copy.
 *   9. Fragments hold highlighted text only: no tag but <span class="pl-…">.
 *  10. Page budget: no page's HTML above 400 KB, no .data above 150 KB, so
 *      file code cannot creep back into pages.
 *  11. No published path has a segment starting with a dot. The Pages
 *      artifact leaves such paths out (actions/upload-pages-artifact archives
 *      with --exclude=.git --exclude=.github --exclude=.[^/]*), so they would
 *      be missing from the live site while present here.
 */
import { existsSync } from "node:fs";
import { readdir, readFile, stat } from "node:fs/promises";
import path from "node:path";
import {
  FRAGMENT_ROOT,
  exampleFileCounts,
  fragmentPaths,
} from "../app/catalog/example-files.ts";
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

// 8. Fragments: one per listed file, nothing else, no .data copies.
const expectedFragments = new Set(
  (await fragmentPaths()).map((p) => decodeURIComponent(p)),
);
const fragmentDir = path.join(CLIENT, FRAGMENT_ROOT);
const builtFragments = new Set<string>();
if (existsSync(fragmentDir)) {
  for (const f of await readdir(fragmentDir, { recursive: true })) {
    const appPath = `/${FRAGMENT_ROOT}/${f.split(path.sep).join("/")}`;
    if (!(await stat(path.join(fragmentDir, f))).isFile()) continue;
    if (appPath.endsWith(".data"))
      problems.push(`${appPath}: unused .data copy of a fragment`);
    else builtFragments.add(appPath);
  }
}
for (const p of expectedFragments)
  if (!builtFragments.has(p)) problems.push(`missing code fragment ${p}`);
for (const p of builtFragments)
  if (!expectedFragments.has(p))
    problems.push(`code fragment for no listed file: ${p}`);
let fileEntries = 0;
for (const file of htmlFiles) {
  const rel = path.relative(CLIENT, file);
  const html = await readFile(file, "utf8");
  const entries = [...html.matchAll(/<details id="file-[^"]*"[^>]*>/g)];
  for (const [tag] of entries) {
    fileEntries += 1;
    const fragment = /data-fragment="([^"]+)"/.exec(tag)?.[1];
    if (!fragment) problems.push(`${rel}: file entry without a fragment`);
    else if (!expectedFragments.has(decodeURIComponent(fragment)))
      problems.push(`${rel}: file entry points to no fragment: ${fragment}`);
  }
}

// 9. Fragment content: the highlighter's spans and nothing else.
const ALLOWED_TAG = /^(?:<span class="pl-[a-z0-9]+">|<\/span>)$/;
for (const p of builtFragments) {
  const text = await readFile(path.join(CLIENT, p.slice(1)), "utf8");
  const foreign = [...text.matchAll(/<[^>]*>/g)]
    .map(([tag]) => tag)
    .filter((tag) => !ALLOWED_TAG.test(tag));
  if (foreign.length > 0)
    problems.push(`${p}: unexpected markup ${foreign.slice(0, 3).join(" ")}`);
}

// 10. Page budget.
//
// The base budget is 400 KB of HTML (150 KB of .data) per page: file code
// must not creep back into pages (docs/catalog/file-delivery-design.md
// §6.8). Catalogue pages also carry one "Explain on Claude / ChatGPT" link
// pair per file, whose markup is proportional to the file count, so the
// HTML budget grows by 0.5 KB per file entry on those pages. The .data
// budget stays flat: the explain links are not loader data.
const KB = 1024;
const HTML_BUDGET_KB = 400;
const PER_FILE_HTML_KB = 0.5;
const fileCounts = await exampleFileCounts();
for (const p of prerenderPaths) {
  const html = htmlFileFor(p);
  const data =
    p === "/" ? path.join(CLIENT, "_.data") : `${path.join(CLIENT, p)}.data`;
  const files = fileCounts.get(p) ?? 0;
  const htmlBudget = (HTML_BUDGET_KB + files * PER_FILE_HTML_KB) * KB;
  if (existsSync(html) && (await stat(html)).size > htmlBudget)
    problems.push(
      `${p}: HTML is ${String(Math.round((await stat(html)).size / KB))} KB, above the ${String(Math.round(htmlBudget / KB))} KB budget${files > 0 ? ` (${String(files)} files)` : ""}`,
    );
  if (existsSync(data) && (await stat(data)).size > 150 * KB)
    problems.push(
      `${p}: .data is ${String(Math.round((await stat(data)).size / KB))} KB, above the 150 KB budget`,
    );
}

// 4. Leaks
const all = await readdir(CLIENT, { recursive: true });
for (const f of all) {
  if (f.endsWith(".map")) problems.push(`source map published: ${f}`);
  if (/\.server\./.test(f)) problems.push(`server-only module published: ${f}`);
  if (f.startsWith(".vite")) problems.push(`build metadata published: ${f}`);
}

// 11. Nothing the Pages artifact would leave out.
for (const f of all) {
  if (f.split(path.sep).some((segment) => segment.startsWith(".")))
    problems.push(`hidden path, never deployed to Pages: ${f}`);
}

if (problems.length > 0) {
  console.error(
    `verify-build: ${problems.length} problem(s)\n  - ${problems.join("\n  - ")}`,
  );
  // exitCode, not process.exit(): exiting at once can cut a long report
  // short when stderr is a pipe, as in CI logs.
  process.exitCode = 1;
} else {
  console.log(
    `verify-build: OK — ${prerenderPaths.length} prerendered routes, ${htmlFiles.length} HTML files with hashed CSP and unique ids, ${fragmentLinks} fragment links resolved, ${builtFragments.size} code fragments for ${fileEntries} file entries, base ${BASE_PATH}`,
  );
}
