import { describe, expect, it } from "vitest";
import { en } from "../app/content/en.server";
import { fr } from "../app/content/fr.server";
import type { Block, SiteContent } from "../app/content/types";
import { PROJECT_SLUGS } from "../app/routes.manifest";

/** Structural fingerprint: same ids, counts and block types in every locale. */
function shape(c: SiteContent) {
  const blocks = (b: Block[]) =>
    b.map((x) =>
      x.type === "list"
        ? `list:${x.items.length}`
        : x.type === "table"
          ? `table:${x.rows.length}`
          : x.type,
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
