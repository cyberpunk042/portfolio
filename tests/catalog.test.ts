import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { parse } from "yaml";
import { getCatalog } from "../app/catalog/catalog.server";
import { buildGraph, cleanLabel, triggersOf } from "../app/catalog/graph";
import {
  DISCIPLINES,
  INFRA_DISCIPLINES,
  INFRA_STACKS,
  TIERS,
} from "../app/catalog/ids";
import { getInfrastructure } from "../app/catalog/infrastructure.server";
import { renderReadme } from "../app/catalog/markdown.server";
import { unpinnedActions } from "../app/catalog/pinning";
import { workflowSchema } from "../app/catalog/schema";

const SHA = "0123456789abcdef0123456789abcdef01234567";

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

describe("README rendering", () => {
  it("disables raw HTML, rewrites relative links and collects H2s", async () => {
    const { html, headings } = await renderReadme(
      [
        "# Title",
        "## First section",
        "<script>alert(1)</script>",
        "See [the workflow](./.github/workflows/ci.yml) and [docs](https://example.com).",
        "## First section",
      ].join("\n\n"),
      "https://github.com/o/r/blob/main/catalog/pipelines/devops/startup",
    );
    expect(html).not.toContain("<script>");
    expect(html).toContain("&lt;script&gt;");
    expect(html).toContain(
      'href="https://github.com/o/r/blob/main/catalog/pipelines/devops/startup/.github/workflows/ci.yml"',
    );
    expect(html).toContain('rel="noreferrer"');
    expect(headings.map((h) => h.id)).toEqual([
      "first-section",
      "first-section-2",
    ]);
  });
});

describe("catalogue content", () => {
  it("has a valid pipeline for every discipline × tier", async () => {
    const catalog = await getCatalog();
    for (const d of DISCIPLINES) {
      for (const t of TIERS) {
        const p = catalog.pipelines[d][t];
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
    for (const d of DISCIPLINES) {
      const used = new Set(
        TIERS.flatMap((t) => catalog.pipelines[d][t].meta.controls),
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
