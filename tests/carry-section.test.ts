/**
 * The catalogue switcher keeps the reader's place (carrySection.ts). These
 * tests run the matching on small cases, then on every pair of real
 * examples: reading "6. One-time setup" of one README and switching lands
 * on "6. One-time setup" of the other.
 */
import { beforeAll, describe, expect, it } from "vitest";
import { getCatalog } from "../app/catalog/catalog.server";
import { getInfrastructure } from "../app/catalog/infrastructure.server";
import { resolveCarriedSection } from "../app/components/carrySection";
import type { TocItem } from "../app/components/PageToc";

/** The README part of an example's contents list, as exampleTocItems builds it. */
const contents = (
  headings: readonly { id: string; text: string }[],
): TocItem[] => [
  { id: "overview", label: "Overview" },
  { id: "graph", label: "Graph" },
  {
    id: "readme",
    label: "Explanation",
    children: headings.map((h) => ({ id: h.id, label: h.text })),
  },
  {
    id: "files",
    label: "Files",
    children: [{ id: "files-.github-workflows", label: ".github/workflows/" }],
  },
];

const heading = (id: string) => ({ id, text: id });

describe("resolveCarriedSection", () => {
  const page = contents([
    heading("1-who-this-is-for"),
    heading("4-security-of-the-pipeline"),
    heading("9-when-to-move-to-the-next-tier"),
    heading("10-validation"),
  ]);

  it("keeps a section every example has", () => {
    expect(resolveCarriedSection(page, { id: "graph" })).toBe("graph");
  });

  it("keeps a heading with the same id", () => {
    expect(
      resolveCarriedSection(page, {
        id: "1-who-this-is-for",
        parent: "readme",
      }),
    ).toBe("1-who-this-is-for");
  });

  it("matches a numbered heading worded differently", () => {
    expect(
      resolveCarriedSection(page, { id: "4-security-model", parent: "readme" }),
    ).toBe("4-security-of-the-pipeline");
    expect(
      resolveCarriedSection(page, {
        id: "9-beyond-this-tier",
        parent: "readme",
      }),
    ).toBe("9-when-to-move-to-the-next-tier");
    expect(
      resolveCarriedSection(page, {
        id: "10-validation-and-known-limitations",
        parent: "readme",
      }),
    ).toBe("10-validation");
  });

  it("does not match on the number alone", () => {
    // Same number, nothing in common: the README's top, not a wrong section.
    expect(
      resolveCarriedSection(page, {
        id: "4-gate-policy-matrix",
        parent: "readme",
      }),
    ).toBe("readme");
  });

  it("matches the same title under another number", () => {
    expect(
      resolveCarriedSection(page, {
        id: "2-who-this-is-for",
        parent: "readme",
      }),
    ).toBe("1-who-this-is-for");
  });

  it("falls back to the group, then to the top", () => {
    expect(
      resolveCarriedSection(page, { id: "files-modules", parent: "files" }),
    ).toBe("files");
    expect(
      resolveCarriedSection(page, {
        id: "root-envs-production",
        parent: "inventory",
      }),
    ).toBeNull();
  });
});

describe("switching between real examples", () => {
  let readmes: { name: string; headings: { id: string; text: string }[] }[][] =
    [];

  beforeAll(async () => {
    const [catalog, infrastructure] = await Promise.all([
      getCatalog(),
      getInfrastructure(),
    ]);
    readmes = [
      Object.entries(catalog.pipelines).flatMap(([discipline, tiers]) =>
        Object.entries(tiers).map(([tier, p]) => ({
          name: `pipelines/${discipline}/${tier}`,
          headings: p.readme.headings,
        })),
      ),
      Object.entries(infrastructure.stacks).flatMap(([discipline, tiers]) =>
        Object.entries(tiers).map(([tier, s]) => ({
          name: `infrastructure/${discipline}/${tier}`,
          headings: s.readme.headings,
        })),
      ),
    ];
  }, 30_000);

  it("lands every numbered section on the same number in the shared outline", () => {
    const misses: string[] = [];
    for (const collection of readmes) {
      // The shared outline: "1. Who this is for" … "10. Validation".
      const standard = collection.filter((r) =>
        r.headings.some((h) => h.id === "1-who-this-is-for"),
      );
      for (const from of standard) {
        for (const to of standard) {
          const items = contents(to.headings);
          for (const h of from.headings) {
            const number = /^(\d+)-/.exec(h.id)?.[1];
            if (!number) continue;
            const landed = resolveCarriedSection(items, {
              id: h.id,
              parent: "readme",
            });
            if (!landed?.startsWith(`${number}-`))
              misses.push(
                `${from.name} ${h.id} → ${to.name}: ${String(landed)}`,
              );
          }
        }
      }
    }
    expect(misses).toEqual([]);
  });

  it("never lands on a heading that does not exist on the page", () => {
    for (const collection of readmes) {
      for (const from of collection) {
        for (const to of collection) {
          const items = contents(to.headings);
          const ids = new Set(
            items.flatMap((i) => [
              i.id,
              ...(i.children ?? []).map((c) => c.id),
            ]),
          );
          for (const h of from.headings) {
            const landed = resolveCarriedSection(items, {
              id: h.id,
              parent: "readme",
            });
            expect(
              landed === null || ids.has(landed),
              `${h.id} → ${String(landed)}`,
            ).toBe(true);
          }
        }
      }
    }
  });
});
