/**
 * Local static server that behaves like GitHub Pages for this site:
 *   - serves build/client under BASE_PATH
 *   - "/x" and "/x/" resolve to "/x/index.html"
 *   - unknown paths get 404.html with HTTP status 404
 *   - hidden paths (any segment starting with ".") get the same 404: they are
 *     never deployed, because actions/upload-pages-artifact archives the
 *     build with --exclude=.git --exclude=.github --exclude=.[^/]* (see
 *     HIDDEN_SEGMENT). Serving them here would hide that, as it once did
 *     (docs/catalog/file-delivery-design.md §12).
 * No dependencies; for local verification and smoke tests only.
 *
 *   node scripts/preview.ts [port]
 */
import { createReadStream, existsSync, statSync } from "node:fs";
import { createServer } from "node:http";
import path from "node:path";
import { BASE_PATH } from "../site.config.ts";

const ROOT = path.resolve("build/client");
const PORT = Number(process.argv[2] ?? process.env.PORT ?? 4173);

const TYPES: Record<string, string> = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
  ".json": "application/json",
  ".data": "text/x-script",
  ".txt": "text/plain; charset=utf-8",
  ".xml": "application/xml",
  ".png": "image/png",
};

/** A path segment the Pages artifact leaves out (upload-pages-artifact). */
const HIDDEN_SEGMENT = /(^|\/)\.[^/]/;

function resolveFile(urlPath: string): string | null {
  const decoded = decodeURIComponent(urlPath);
  if (HIDDEN_SEGMENT.test(decoded)) return null; // not in the artifact
  const candidate = path.normalize(path.join(ROOT, decoded));
  if (!candidate.startsWith(ROOT)) return null; // path traversal
  if (existsSync(candidate) && statSync(candidate).isFile()) return candidate;
  const index = path.join(candidate, "index.html");
  if (existsSync(index)) return index;
  return null;
}

createServer((req, res) => {
  const url = new URL(req.url ?? "/", "http://localhost");
  if (url.pathname === BASE_PATH.replace(/\/$/, "")) {
    res.writeHead(301, { Location: BASE_PATH }).end();
    return;
  }
  const inBase = url.pathname.startsWith(BASE_PATH);
  const file = inBase
    ? resolveFile(url.pathname.slice(BASE_PATH.length - 1))
    : null;
  const target = file ?? path.join(ROOT, "404.html");
  res.writeHead(file ? 200 : 404, {
    "Content-Type": TYPES[path.extname(target)] ?? "application/octet-stream",
  });
  createReadStream(target).pipe(res);
}).listen(PORT, () => {
  console.log(
    `Preview (GitHub Pages emulation): http://localhost:${PORT}${BASE_PATH}`,
  );
});
