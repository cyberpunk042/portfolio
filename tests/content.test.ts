import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { en } from "../app/content/en.server";
import { fr } from "../app/content/fr.server";
import type { Block, Picture, SiteContent } from "../app/content/types";
import { PROJECT_SLUGS } from "../app/routes.manifest";

function pictures(b: Block): Picture[] {
  if (b.type === "showcase") return [b.main, b.phone];
  return b.type === "gallery" ? b.items.map((i) => i.picture) : [];
}

/** Width and height of a lossy WebP file, from its frame header. */
function webpSize(file: Buffer): [number, number] {
  expect(file.toString("latin1", 8, 16)).toBe("WEBPVP8 ");
  return [file.readUInt16LE(26) & 0x3fff, file.readUInt16LE(28) & 0x3fff];
}

/** Structural fingerprint: same ids, counts and block types in every locale. */
function shape(c: SiteContent) {
  const blocks = (b: Block[]) =>
    b.map((x) =>
      x.type === "list"
        ? `list:${x.items.length}`
        : x.type === "table"
          ? `table:${x.rows.length}`
          : x.type === "bars"
            ? `bars:${x.items.map((i) => i.value).join()}`
            : `${x.type}:${pictures(x)
                .map((p) => p.file)
                .join()}`,
    );
  return {
    highlights: c.profile.highlights.length,
    summary: c.profile.summary.length,
    availableFrom: c.profile.availableFrom,
    roles: c.experience.roles.map((r) => [
      r.id,
      r.start,
      r.end,
      r.bullets.length,
      r.projects?.length ?? 0,
    ]),
    earlier: c.experience.earlier.length,
    skills: c.skills.groups.map((g) => [g.id, g.items.length]),
    projects: c.projects.items.map((p) => [
      p.slug,
      p.kind,
      p.links.length,
      blocks(p.body),
    ]),
  };
}

describe("content", () => {
  it("has the same structure in English and French", () => {
    expect(shape(fr)).toEqual(shape(en));
  });

  it("has exactly one project per prerendered slug, in manifest order", () => {
    for (const c of [en, fr]) {
      expect(c.projects.items.map((p) => p.slug)).toEqual([...PROJECT_SLUGS]);
    }
  });

  it("lists roles newest first with valid periods", () => {
    for (const c of [en, fr]) {
      const starts = c.experience.roles.map((r) => r.start);
      // Freelance overlapped salaried roles, so compare only salaried ordering.
      const salaried = c.experience.roles
        .filter((r) => r.id !== "freelance")
        .map((r) => r.start);
      expect([...salaried].sort().reverse()).toEqual(salaried);
      for (const r of c.experience.roles) {
        if (r.end) expect(r.end >= r.start).toBe(true);
      }
      expect(starts.length).toBeGreaterThan(0);
    }
  });

  it("shows pictures that exist, with their real size and a description", () => {
    for (const c of [en, fr]) {
      const all = c.projects.items.flatMap((p) => [
        ...(p.cover ? [p.cover] : []),
        ...p.body.flatMap(pictures),
      ]);
      expect(all.length).toBeGreaterThan(0);
      for (const p of all) {
        const file = readFileSync(`public/images/projects/${p.file}`);
        expect([p.width, p.height], p.file).toEqual(webpSize(file));
        expect(file.length, p.file).toBeLessThan(200_000);
        expect(p.alt.length).toBeGreaterThan(20);
      }
    }
  });

  it("does not publish a phone number", () => {
    const text = JSON.stringify([en, fr]);
    expect(text).not.toMatch(/\(?\d{3}\)?[\s.-]\d{3}[\s.-]\d{4}/);
  });

  it("links only to https URLs", () => {
    for (const c of [en, fr]) {
      for (const p of c.projects.items)
        for (const l of p.links) expect(l.href).toMatch(/^https:\/\//);
    }
  });
});
