import { describe, expect, it } from "vitest";
import { sitemapXml } from "../scripts/sitemap.ts";
import { BASE_PATH, SITE_ORIGIN } from "../site.config.ts";
import { prerenderPaths } from "../app/routes.manifest.ts";

const FIXED = new Date("2026-12-18T12:00:00Z");

describe("sitemap.xml", () => {
  const xml = sitemapXml(FIXED);

  it("covers every prerendered page exactly once", () => {
    const locs = [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1]);
    expect(locs.length).toBe(prerenderPaths.length);
    expect(new Set(locs).size).toBe(locs.length);
    const base = SITE_ORIGIN.replace(/\/$/, "") + BASE_PATH.replace(/\/$/, "");
    for (const p of prerenderPaths) {
      expect(locs).toContain(`${base}${p === "/" ? "/" : `${p}/`}`);
    }
  });

  it("uses absolute URLs under the base path and ISO lastmod dates", () => {
    expect(xml).toContain(
      `<lastmod>${FIXED.toISOString().slice(0, 10)}</lastmod>`,
    );
    for (const m of xml.matchAll(/<loc>([^<]+)<\/loc>/g)) {
      const loc = m[1] ?? "";
      expect(loc.startsWith(`${SITE_ORIGIN}${BASE_PATH}`)).toBe(true);
    }
  });

  it("prioritises the home page and the catalogue indexes", () => {
    const entries = xml
      .split("<url>")
      .slice(1)
      .map((chunk) => ({
        loc: chunk.match(/<loc>([^<]+)<\/loc>/)?.[1] ?? "",
        priority: chunk.match(/<priority>([^<]+)<\/priority>/)?.[1] ?? "",
      }));
    const base = SITE_ORIGIN.replace(/\/$/, "") + BASE_PATH.replace(/\/$/, "");
    expect(entries.find((e) => e.loc === `${base}/`)?.priority).toBe("1.0");
    const indexes = entries.filter((e) =>
      /\/(fr\/)?(pipelines|infrastructure)\/$/.test(e.loc),
    );
    expect(indexes.length).toBe(4);
    for (const e of indexes) expect(e.priority).toBe("0.9");
  });

  it("is a well-formed urlset", () => {
    expect(xml.startsWith('<?xml version="1.0" encoding="UTF-8"?>')).toBe(true);
    expect(xml).toContain(
      '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    );
    expect(xml.trimEnd().endsWith("</urlset>")).toBe(true);
  });
});
