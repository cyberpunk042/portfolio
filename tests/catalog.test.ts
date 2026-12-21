import { mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { beforeAll, describe, expect, it } from "vitest";
import { parse } from "yaml";
import { getCatalog, requirePipeline } from "../app/catalog/catalog.server";
import { fileAnchor, groupAnchor } from "../app/catalog/files";
import { buildGraph, cleanLabel, triggersOf } from "../app/catalog/graph";
import {
  DISCIPLINES,
  hasPipeline,
  INFRA_DISCIPLINES,
  INFRA_STACKS,
  PIPELINES,
  TIERS,
} from "../app/catalog/ids";
import { getInfrastructure } from "../app/catalog/infrastructure.server";
import { renderReadme } from "../app/catalog/markdown.server";
import { unpinnedActions } from "../app/catalog/pinning";
import {
  pipelineFileSchema,
  stackFileSchema,
  SUMMARY_MAX_WORDS,
  WHY_MAX_WORDS,
  workflowSchema,
} from "../app/catalog/schema";
import { LOCALES, type Locale } from "../app/content/types";

const SHA = "0123456789abcdef0123456789abcdef01234567";

// Loading the catalogue reads all 18 examples, renders each README in both
// locales and highlights every file; both loaders cache the result. Load it
// once here, so that one-time cost is not charged to whichever test happens
// to call it first (measured at about 4-5 s on a CI-sized machine).
beforeAll(async () => {
  await Promise.all([getCatalog(), getInfrastructure()]);
}, 30_000);

function graphOf(yaml: string) {
  return buildGraph(
    ".github/workflows/x.yml",
    workflowSchema.parse(parse(yaml)),
  );
}

describe("action pinning", () => {
  it("accepts full commit SHAs, local references and digest-pinned images", () => {
    const text = [
      `- uses: actions/checkout@${SHA} # v7`,
      `  uses: "owner/repo/.github/workflows/w.yml@${SHA}"`,
      "uses: ./.github/workflows/_deploy.yml",
      `- uses: docker://alpine@sha256:${"a".repeat(64)}`,
    ].join("\n");
    expect(unpinnedActions(text)).toEqual([]);
  });

  it("rejects tags, branches, short SHAs and tag-only images", () => {
    const text = [
      "- uses: actions/checkout@v7",
      "  uses: owner/repo@main",
      "- uses: owner/repo@0123456",
      "- uses: docker://alpine:3.22",
    ].join("\n");
    expect(unpinnedActions(text)).toEqual([
      "actions/checkout@v7",
      "owner/repo@main",
      "owner/repo@0123456",
      "docker://alpine:3.22",
    ]);
  });
});

describe("workflow graph", () => {
  it("levels jobs by longest dependency path and flags their kind", () => {
    const g = graphOf(`
name: demo
on: [push, pull_request]
jobs:
  a: { runs-on: ubuntu-latest, steps: [{ run: "true" }] }
  b: { needs: a, runs-on: ubuntu-latest, steps: [{ run: "true" }] }
  c:
    needs: [a, b]
    if: github.ref == 'refs/heads/main'
    uses: ./.github/workflows/_deploy.yml
  d:
    needs: c
    environment: production
    strategy: { matrix: { v: [1, 2] } }
    runs-on: ubuntu-latest
    steps: [{ run: "true" }, { run: "true" }]
`);
    expect(g.triggers).toEqual(["push", "pull_request"]);
    expect(Object.fromEntries(g.jobs.map((j) => [j.id, j.level]))).toEqual({
      a: 0,
      b: 1,
      c: 2,
      d: 3,
    });
    const c = g.jobs.find((j) => j.id === "c");
    expect(c).toMatchObject({ kind: "reusable", conditional: true });
    expect(c?.calls).toBe("./.github/workflows/_deploy.yml");
    const d = g.jobs.find((j) => j.id === "d");
    expect(d).toMatchObject({
      environment: "production",
      matrix: true,
      steps: 2,
    });
    expect(g.levels).toBe(4);
  });

  it("rejects unknown needs and dependency cycles", () => {
    expect(() =>
      graphOf(
        "on: push\njobs:\n  a: { needs: missing, runs-on: x, steps: [] }",
      ),
    ).toThrow(/missing/);
    expect(() =>
      graphOf(
        "on: push\njobs:\n  a: { needs: b, runs-on: x, steps: [] }\n  b: { needs: a, runs-on: x, steps: [] }",
      ),
    ).toThrow(/cycle/i);
  });

  it("normalises expressions in labels and trigger shapes", () => {
    expect(cleanLabel("Test (${{ matrix.node }})")).toBe("Test (‹node›)");
    expect(triggersOf("push")).toEqual(["push"]);
    expect(triggersOf({ schedule: [], workflow_dispatch: null })).toEqual([
      "schedule",
      "workflow_dispatch",
    ]);
  });
});

function fixtureRepo(): string {
  const root = mkdtempSync(path.join(tmpdir(), "readme-links-"));
  for (const file of [
    "catalog/pipelines/devops/startup/.github/workflows/ci.yml",
    "catalog/pipelines/devops/scaleup/README.md",
    "catalog/infrastructure/mlops/enterprise/bootstrap/main.tf",
    "catalog/infrastructure/mlops/enterprise/README.md",
    "catalog/infrastructure/mlops/enterprise/TUTORIAL.md",
    "docs/catalog/iac-design.md",
  ]) {
    mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
    writeFileSync(path.join(root, file), "");
  }
  return root;
}

const CONTEXT = {
  dir: "catalog/pipelines/devops/startup",
  blobRoot: "https://github.com/o/r/blob/main",
  base: "/portfolio",
  files: [".github/workflows/ci.yml"],
  document: "README.md" as const,
};

describe("README rendering", () => {
  it("disables raw HTML and collects H2s with unique ids", async () => {
    const { html, headings } = await renderReadme(
      [
        "# Title",
        "## First section",
        "<script>alert(1)</script>",
        "## First section",
      ].join("\n\n"),
      { ...CONTEXT, root: fixtureRepo() },
    );
    expect(html.en).not.toContain("<script>");
    expect(html.en).toContain("&lt;script&gt;");
    expect(headings.map((h) => h.id)).toEqual([
      "first-section",
      "first-section-1",
    ]);
  });

  it("keeps links to what the site renders on the site, in the reader's locale (UX-15)", async () => {
    const { html } = await renderReadme(
      [
        "[workflow](./.github/workflows/ci.yml)",
        "[setup](../scaleup/README.md#6-one-time-setup)",
        "[bootstrap](../../../infrastructure/mlops/enterprise/bootstrap/main.tf)",
        "[design](../../../../docs/catalog/iac-design.md#3-tiers)",
        "[external](https://example.com)",
      ].join("\n\n"),
      { ...CONTEXT, root: fixtureRepo() },
    );
    // Own file: its entry in this page's Files section.
    expect(html.en).toContain('href="#file-dot-github-workflows-ci-yml"');
    // Another example's README: that page and section, with the locale.
    expect(html.en).toContain(
      'href="/portfolio/pipelines/devops/scaleup#6-one-time-setup"',
    );
    expect(html.fr).toContain(
      'href="/portfolio/fr/pipelines/devops/scaleup#6-one-time-setup"',
    );
    // Another example's file: that page's Files entry.
    expect(html.en).toContain(
      'href="/portfolio/infrastructure/mlops/enterprise#file-bootstrap-main-tf"',
    );
    // Not rendered by the site: GitHub, without leaking the referrer.
    expect(html.en).toContain(
      'href="https://github.com/o/r/blob/main/docs/catalog/iac-design.md#3-tiers" rel="noreferrer"',
    );
    expect(html.en).toContain('href="https://example.com" rel="noreferrer"');
  });

  it("sends tutorial links to the tutorial page, and a tutorial's links to its stack's page", async () => {
    // A README linking to a stack's tutorial.
    const fromReadme = await renderReadme(
      "[tutorial](../../../infrastructure/mlops/enterprise/TUTORIAL.md#4-sign-in)",
      { ...CONTEXT, root: fixtureRepo() },
    );
    expect(fromReadme.html.en).toContain(
      'href="/portfolio/infrastructure/mlops/enterprise/tutorial#4-sign-in"',
    );
    expect(fromReadme.html.fr).toContain(
      'href="/portfolio/fr/infrastructure/mlops/enterprise/tutorial#4-sign-in"',
    );
    // The tutorial itself: its stack's README and files are on another page.
    const { html } = await renderReadme(
      [
        "[readme](./README.md#6-one-time-setup)",
        "[file](./bootstrap/main.tf)",
        "[self](./TUTORIAL.md#appendix)",
      ].join("\n\n"),
      {
        ...CONTEXT,
        dir: "catalog/infrastructure/mlops/enterprise",
        files: ["bootstrap/main.tf"],
        document: "TUTORIAL.md",
        root: fixtureRepo(),
      },
    );
    expect(html.en).toContain(
      'href="/portfolio/infrastructure/mlops/enterprise#6-one-time-setup"',
    );
    expect(html.en).toContain(
      'href="/portfolio/infrastructure/mlops/enterprise#file-bootstrap-main-tf"',
    );
    expect(html.en).toContain('href="#appendix"');
  });

  it("fails the build on a link to a file that does not exist", async () => {
    await expect(
      renderReadme("[gone](./missing.tf)", {
        ...CONTEXT,
        root: fixtureRepo(),
      }),
    ).rejects.toThrow("links to a missing file: ./missing.tf");
  });
});

describe("README links across the catalogue (UX-15)", () => {
  it("land on an element that exists on the target page, in both locales", async () => {
    const catalog = await getCatalog();
    const infra = await getInfrastructure();
    const pages = new Map<
      string,
      { html: Record<Locale, string>; ids: Set<string> }
    >();
    const add = (
      key: string,
      example: {
        readme: { html: Record<Locale, string> };
        files: { path: string }[];
      },
      // The page's own section ids, besides the document's headings.
      sections = ["readme", "files"],
    ) => {
      const ids = new Set(sections);
      for (const m of example.readme.html.en.matchAll(/ id="([^"]+)"/g))
        ids.add(m[1] ?? "");
      for (const f of example.files) {
        ids.add(fileAnchor(f.path));
        const slash = f.path.indexOf("/");
        ids.add(groupAnchor(slash === -1 ? null : f.path.slice(0, slash)));
      }
      pages.set(key, { html: example.readme.html, ids });
    };
    for (const d of DISCIPLINES)
      for (const t of PIPELINES[d])
        add(`/pipelines/${d}/${t}`, requirePipeline(catalog, d, t));
    for (const d of INFRA_DISCIPLINES)
      for (const t of INFRA_STACKS[d]) {
        const stack = infra.stacks[d]?.[t];
        if (!stack) continue;
        add(`/infrastructure/${d}/${t}`, stack);
        // The tutorial's page: its own headings, no Files section.
        add(
          `/infrastructure/${d}/${t}/tutorial`,
          { readme: stack.tutorial, files: [] },
          ["overview", "tutorial"],
        );
      }

    let internal = 0;
    const broken: string[] = [];
    for (const [page, { html }] of pages) {
      for (const locale of LOCALES) {
        const prefix = locale === "en" ? "/portfolio" : `/portfolio/${locale}`;
        for (const m of html[locale].matchAll(/<a href="([^"]+)"/g)) {
          const href = m[1] ?? "";
          // Only files the site does not show (an example's catalog.yaml, the
          // starters under catalog/starters/) may stay on GitHub.
          if (
            /\/blob\/main\/catalog\/(pipelines|infrastructure)\/(?!.*\/catalog\.yaml(#|$))/.test(
              href,
            )
          )
            broken.push(
              `${page}: GitHub link to a file the site shows ${href}`,
            );
          if (!href.startsWith("#") && !href.startsWith("/")) continue;
          internal++;
          let target = page;
          let fragment = href.slice(1);
          if (!href.startsWith("#")) {
            const rest = href.slice(prefix.length);
            const otherLocale = LOCALES.some(
              (l) => l !== locale && l !== "en" && rest.startsWith(`/${l}/`),
            );
            if (!href.startsWith(`${prefix}/`) || otherLocale) {
              broken.push(`${page} (${locale}): wrong locale ${href}`);
              continue;
            }
            const hashAt = rest.indexOf("#");
            target = hashAt === -1 ? rest : rest.slice(0, hashAt);
            fragment = hashAt === -1 ? "" : rest.slice(hashAt + 1);
          }
          const dest = pages.get(target);
          if (!dest) broken.push(`${page} (${locale}): no page ${href}`);
          else if (fragment && !dest.ids.has(fragment))
            broken.push(`${page} (${locale}): no #${fragment} on ${target}`);
        }
      }
    }
    expect(broken).toEqual([]);
    expect(internal).toBeGreaterThan(400);
  });
});

describe("catalogue content", () => {
  it("has a valid pipeline for every published discipline × tier", async () => {
    const catalog = await getCatalog();
    for (const d of DISCIPLINES) {
      expect(PIPELINES[d].length, d).toBeGreaterThan(0);
      for (const t of TIERS) {
        if (!hasPipeline(d, t)) {
          expect(catalog.pipelines[d][t], `${d}/${t}`).toBeUndefined();
          continue;
        }
        const p = requirePipeline(catalog, d, t);
        expect(p.meta.id).toBe(`${d}-${t}`);
        expect(p.graphs.length, `${d}/${t} graphs`).toBeGreaterThan(0);
        expect(
          p.readme.headings.length,
          `${d}/${t} README sections`,
        ).toBeGreaterThan(3);
      }
    }
  });

  it("assigns every declared control to at least one tier", async () => {
    const catalog = await getCatalog();
    // A discipline still being published declares only the controls of the
    // tiers it has; each later tier adds its own.
    for (const d of DISCIPLINES) {
      const used = new Set(
        PIPELINES[d].flatMap(
          (t) => requirePipeline(catalog, d, t).meta.controls,
        ),
      );
      const unused = catalog.disciplines[d].controls
        .map((c) => c.id)
        .filter((id) => !used.has(id));
      expect(unused, d).toEqual([]);
    }
  });

  it("keeps this repository's security workflows identical to the enterprise example", () => {
    for (const name of ["_secrets.yml", "_sast.yml", "_sca.yml"]) {
      const live = readFileSync(`.github/workflows/${name}`, "utf8");
      const example = readFileSync(
        `catalog/pipelines/devsecops/enterprise/.github/workflows/${name}`,
        "utf8",
      );
      expect(live, name).toBe(example);
    }
  });
});

describe("infrastructure catalogue", () => {
  it("loads every published stack with its graphs, README and inventory", async () => {
    const infra = await getInfrastructure();
    for (const d of INFRA_DISCIPLINES) {
      for (const t of INFRA_STACKS[d]) {
        const s = infra.stacks[d]?.[t];
        expect(s, `${d}/${t}`).toBeDefined();
        if (!s) continue;
        expect(s.meta.id).toBe(`${d}-${t}`);
        expect(s.graphs.length, `${d}/${t} graphs`).toBeGreaterThan(0);
        expect(
          s.readme.headings.length,
          `${d}/${t} README sections`,
        ).toBeGreaterThan(3);
        expect(s.inventory.map((r) => r.path)).toEqual(s.meta.roots);
        for (const root of s.inventory) {
          expect(
            root.total,
            `${d}/${t} ${root.path} resources`,
          ).toBeGreaterThan(0);
        }
      }
    }
  });

  it("expands local modules into what they declare", async () => {
    const infra = await getInfrastructure();
    const platform = infra.stacks.devops?.enterprise?.inventory.find(
      (r) => r.path === "envs/production/platform",
    );
    const environment = platform?.modules.find(
      (m) => m.dir === "modules/environment",
    );
    expect(environment).toBeDefined();
    expect(environment?.modules.map((m) => m.dir)).toEqual(
      expect.arrayContaining(["modules/network", "modules/eks"]),
    );
    expect(environment?.resources.map((r) => r.type)).toContain(
      "aws_eks_capability",
    );
    const own = environment?.resources.reduce((n, r) => n + r.count, 0) ?? 0;
    const below = environment?.modules.reduce((n, m) => n + m.total, 0) ?? 0;
    expect(environment?.total).toBe(own + below);
  });

  it("assigns every declared control to at least one published stack", async () => {
    const infra = await getInfrastructure();
    for (const d of INFRA_DISCIPLINES) {
      const used = new Set(
        INFRA_STACKS[d].flatMap(
          (t) => infra.stacks[d]?.[t]?.meta.controls ?? [],
        ),
      );
      const unused = (infra.disciplines[d]?.controls ?? [])
        .map((c) => c.id)
        .filter((id) => !used.has(id));
      expect(unused, d).toEqual([]);
    }
  });
});

describe("card summaries (UX-17)", () => {
  it("rejects a summary over the word limit", () => {
    const base = parse(
      readFileSync("catalog/pipelines/devops/startup/catalog.yaml", "utf8"),
    ) as Record<string, unknown>;
    const long = Array.from({ length: SUMMARY_MAX_WORDS.en + 1 }, () => "word");
    expect(
      pipelineFileSchema.safeParse({
        ...base,
        summary: { en: long.join(" "), fr: "court" },
      }).success,
    ).toBe(false);
    expect(pipelineFileSchema.safeParse(base).success).toBe(true);
  });
});

describe('card "why" (what problem an example solves)', () => {
  const load = (path: string) =>
    parse(readFileSync(path, "utf8")) as Record<string, unknown>;
  const words = (n: number) =>
    Array.from({ length: n }, () => "word").join(" ");

  it("is required on every pipeline and stack", () => {
    const { why: _pipelineWhy, ...pipeline } = load(
      "catalog/pipelines/devops/startup/catalog.yaml",
    );
    const { why: _stackWhy, ...stack } = load(
      "catalog/infrastructure/devops/startup/catalog.yaml",
    );
    expect(pipelineFileSchema.safeParse(pipeline).success).toBe(false);
    expect(stackFileSchema.safeParse(stack).success).toBe(false);
  });

  it("rejects one over the word limit, in either language", () => {
    const base = load("catalog/pipelines/devops/startup/catalog.yaml");
    const at = (en: number, fr: number) =>
      pipelineFileSchema.safeParse({
        ...base,
        why: { en: words(en), fr: words(fr) },
      }).success;
    expect(at(WHY_MAX_WORDS.en, WHY_MAX_WORDS.fr)).toBe(true);
    expect(at(WHY_MAX_WORDS.en + 1, 5)).toBe(false);
    expect(at(5, WHY_MAX_WORDS.fr + 1)).toBe(false);
  });

  it("says something the summary does not repeat", async () => {
    const catalog = await getCatalog();
    const infra = await getInfrastructure();
    const metas = [
      ...DISCIPLINES.flatMap((d) =>
        PIPELINES[d].map((t) => requirePipeline(catalog, d, t).meta),
      ),
      ...INFRA_DISCIPLINES.flatMap((d) =>
        INFRA_STACKS[d].map((t) => infra.stacks[d]?.[t]?.meta),
      ),
    ];
    expect(metas).toHaveLength(
      DISCIPLINES.reduce(
        (n, d) => n + PIPELINES[d].length + INFRA_STACKS[d].length,
        0,
      ),
    );
    for (const meta of metas) {
      for (const locale of LOCALES) {
        expect(meta?.why[locale], meta?.id).toBeTruthy();
        expect(meta?.summary[locale]).not.toContain(meta?.why[locale]);
      }
    }
  });
});

describe("README tables (UX-19)", () => {
  it("name every header cell, in every README", async () => {
    const catalog = await getCatalog();
    const infra = await getInfrastructure();
    const readmes = [
      ...DISCIPLINES.flatMap((d) =>
        PIPELINES[d].map(
          (t) =>
            [`pipelines/${d}/${t}`, requirePipeline(catalog, d, t)] as const,
        ),
      ),
      ...INFRA_DISCIPLINES.flatMap((d) =>
        INFRA_STACKS[d].map(
          (t) => [`infrastructure/${d}/${t}`, infra.stacks[d]?.[t]] as const,
        ),
      ),
    ];
    const empty = readmes
      .filter(([, example]) =>
        /<th[^>]*>\s*<\/th>/.test(example?.readme.html.en ?? ""),
      )
      .map(([name]) => name);
    expect(readmes).toHaveLength(
      DISCIPLINES.reduce(
        (n, d) => n + PIPELINES[d].length + INFRA_STACKS[d].length,
        0,
      ),
    );
    expect(empty).toEqual([]);
  });
});

describe("stack chips (UX-20)", () => {
  it("rejects an item split by an unquoted comma", () => {
    const base = parse(
      readFileSync("catalog/pipelines/devops/startup/catalog.yaml", "utf8"),
    ) as Record<string, unknown>;
    const split = parse("[GKE Standard (private, DNS endpoint)]") as string[];
    expect(split).toEqual(["GKE Standard (private", "DNS endpoint)"]);
    expect(
      pipelineFileSchema.safeParse({ ...base, stack: split }).success,
    ).toBe(false);
    expect(
      pipelineFileSchema.safeParse({
        ...base,
        stack: ["GKE Standard (private, DNS endpoint)"],
      }).success,
    ).toBe(true);
  });
});

describe("status and evidence", () => {
  const load = (file: string) =>
    parse(readFileSync(file, "utf8")) as Record<string, unknown>;
  const cases = [
    [
      "pipeline",
      pipelineFileSchema,
      "catalog/pipelines/devops/startup/catalog.yaml",
    ],
    [
      "stack",
      stackFileSchema,
      "catalog/infrastructure/devops/startup/catalog.yaml",
    ],
  ] as const;
  const RUN = "https://github.com/cyberpunk042/devops-startup-demo";

  it.each(cases)(
    "a %s marked executed links to its evidence",
    (_, schema, file) => {
      const { evidence: _evidence, ...base } = load(file);
      const ok = (meta: Record<string, unknown>) =>
        schema.safeParse(meta).success;
      expect(ok({ ...base, status: "executed", evidence: RUN })).toBe(true);
      expect(ok({ ...base, status: "executed" })).toBe(false);
      expect(
        ok({ ...base, status: "statically-validated", evidence: RUN }),
      ).toBe(false);
      expect(
        ok({ ...base, status: "executed", evidence: "http://github.com/x" }),
      ).toBe(false);
      expect(
        ok({ ...base, status: "executed", evidence: "https://example.com/x" }),
      ).toBe(false);
    },
  );
});
