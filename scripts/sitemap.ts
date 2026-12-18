/**
 * Generates build/client/sitemap.xml from the prerender path list.
 *
 * Runs in `buildEnd` (react-router.config.ts), after the Pages layout is
 * finalised, so URLs are the deployed ones: SITE_ORIGIN + BASE_PATH + app
 * path, with a trailing slash (Pages serves deep links as directory indexes).
 *
 * Priority reflects how a visitor is expected to arrive: the home page and
 * the two catalogue indexes first, individual examples after. The French
 * locale mirrors the English one.
 */
import { writeFile } from "node:fs/promises";
import path from "node:path";
import { prerenderPaths } from "../app/routes.manifest.ts";
import { BASE_PATH, SITE_ORIGIN } from "../site.config.ts";

function priorityOf(appPath: string): string {
  if (appPath === "/") return "1.0";
  if (/^\/(fr\/)?(pipelines|infrastructure)$/.test(appPath)) return "0.9";
  return "0.7";
}

export function sitemapXml(buildDate = new Date()): string {
  const base = SITE_ORIGIN.replace(/\/$/, "") + BASE_PATH.replace(/\/$/, "");
  const entries = prerenderPaths.map((appPath) => {
    const loc = `${base}${appPath === "/" ? "/" : `${appPath}/`}`;
    return [
      "  <url>",
      `    <loc>${loc}</loc>`,
      `    <lastmod>${buildDate.toISOString().slice(0, 10)}</lastmod>`,
      `    <priority>${priorityOf(appPath)}</priority>`,
      "  </url>",
    ].join("\n");
  });
  return [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    ...entries,
    "</urlset>",
    "",
  ].join("\n");
}

export async function writeSitemap(clientDir: string): Promise<void> {
  const file = path.join(clientDir, "sitemap.xml");
  await writeFile(file, sitemapXml(), "utf8");
}
