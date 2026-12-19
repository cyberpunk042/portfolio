/**
 * Content Security Policy for a header-less static host.
 *
 * GitHub Pages cannot send response headers, so the policy is delivered as a
 * <meta http-equiv> tag. React Router's prerendered pages contain inline
 * scripts (hydration context, module bootstrap, scroll restoration); instead
 * of weakening the policy with 'unsafe-inline', each page gets the SHA-256
 * hashes of exactly the inline scripts it contains.
 *
 * Limits of meta-delivered CSP (documented, not ignorable): frame-ancestors,
 * report-uri/report-to and sandbox are ignored by browsers in <meta>.
 *
 * Node-only module; imported by react-router.config.ts (buildEnd) and by
 * scripts/verify-build.ts.
 */
import { createHash } from "node:crypto";
import { readdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { FRAGMENT_ROOT } from "../app/catalog/example-files.ts";

const INLINE_SCRIPT = /<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)<\/script>/gi;
const CSP_META =
  /<meta http-equiv="Content-Security-Policy" content="[^"]*"\s*\/?>/i;
const CHARSET_META = /<meta charSet="utf-8"\s*\/?>/i;

export function inlineScriptHashes(html: string): string[] {
  const hashes = new Set<string>();
  for (const match of html.matchAll(INLINE_SCRIPT)) {
    const body = match[1] ?? "";
    if (body.length === 0) continue;
    hashes.add(
      `'sha256-${createHash("sha256").update(body, "utf8").digest("base64")}'`,
    );
  }
  return [...hashes].sort();
}

export function buildPolicy(scriptHashes: readonly string[]): string {
  const directives: Record<string, string[]> = {
    "default-src": ["'none'"],
    "script-src": ["'self'", ...scriptHashes],
    "style-src": ["'self'"],
    "img-src": ["'self'", "data:"],
    "font-src": ["'self'"],
    "connect-src": ["'self'"],
    "manifest-src": ["'self'"],
    "base-uri": ["'self'"],
    "form-action": ["'none'"],
    "upgrade-insecure-requests": [],
  };
  return Object.entries(directives)
    .map(([name, values]) => [name, ...values].join(" "))
    .join("; ");
}

export function policyFromHtml(html: string): string | null {
  const match = html.match(
    /<meta http-equiv="Content-Security-Policy" content="([^"]*)"/i,
  );
  return (
    match?.[1]?.replaceAll("&#x27;", "'").replaceAll("&apos;", "'") ?? null
  );
}

export function withPolicy(html: string): string {
  const withoutOld = html.replace(CSP_META, "");
  const policy = buildPolicy(inlineScriptHashes(withoutOld));
  const tag = `<meta http-equiv="Content-Security-Policy" content="${policy}"/>`;
  if (!CHARSET_META.test(withoutOld)) {
    throw new Error(
      "CSP injection: <meta charSet> not found; cannot place policy before scripts.",
    );
  }
  return withoutOld.replace(CHARSET_META, (charset) => `${charset}${tag}`);
}

/**
 * HTML documents of the build. The catalogue code fragments under
 * catalog-files/ are not documents: they have no <head> to carry a policy,
 * and they are inserted into a page whose own policy applies to them
 * (docs/catalog/file-delivery-design.md §6.6). verify-build checks they hold
 * no script.
 */
export async function listHtmlFiles(dir: string): Promise<string[]> {
  const entries = await readdir(dir, { withFileTypes: true, recursive: true });
  const fragments = path.join(dir, FRAGMENT_ROOT);
  return entries
    .filter((e) => e.isFile() && e.name.endsWith(".html"))
    .filter(
      (e) =>
        e.parentPath !== fragments &&
        !e.parentPath.startsWith(fragments + path.sep),
    )
    .map((e) => path.join(e.parentPath, e.name))
    .sort();
}

export async function applyContentSecurityPolicy(
  clientDir: string,
): Promise<void> {
  const files = await listHtmlFiles(clientDir);
  for (const file of files) {
    const html = await readFile(file, "utf8");
    await writeFile(file, withPolicy(html), "utf8");
  }
  console.log(`CSP: injected hashed policy into ${files.length} HTML files`);
}
