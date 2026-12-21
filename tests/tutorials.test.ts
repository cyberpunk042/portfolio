/**
 * Every published example pair (a stack and the pipeline it serves) has a
 * TUTORIAL.md beside the stack that takes a reader from an empty repository
 * to a first deployment. These checks keep the tutorials complete as the
 * code changes:
 *
 *   - every variable and secret a workflow of the pair reads is named in
 *     the tutorial, so a reader is never left guessing where one comes from;
 *   - every Terraform input a root requires, and no workflow supplies as
 *     TF_VAR_*, is named in it, so a reader knows to provide it;
 *   - every relative link points to a file that exists;
 *   - every acronym is spelled out (the README standard's rule).
 */
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { parse } from "yaml";
import { DISCIPLINES, INFRA_STACKS } from "../app/catalog/ids";
import { undefinedAcronyms } from "./readme-standard";

const CATALOG = path.resolve(__dirname, "../catalog");

/** The opening and closing blocks every tutorial has, in this order. */
const MARKERS = [
  "**What you will have at the end.**",
  "**What this tutorial adds to the README files.**",
  "**Time and cost.**",
  "**Who does what.**",
  "### Words used on this page",
  "## Appendix: every variable and secret",
] as const;

function filesUnder(dir: string, keep: (file: string) => boolean): string[] {
  if (!existsSync(dir)) return [];
  return readdirSync(dir, { recursive: true, encoding: "utf8" })
    .filter((f) => !f.split(path.sep).includes(".terraform"))
    .map((f) => path.join(dir, f))
    .filter((f) => statSync(f).isFile() && keep(f));
}

const workflowsOf = (dir: string) =>
  filesUnder(path.join(dir, ".github/workflows"), (f) => /\.ya?ml$/.test(f));

/** Names read as vars.X / secrets.X by the pair's workflows (GITHUB_TOKEN is GitHub's own). */
function namesRead(files: readonly string[]): {
  vars: Set<string>;
  secrets: Set<string>;
} {
  const vars = new Set<string>();
  const secrets = new Set<string>();
  for (const f of files) {
    const text = readFileSync(f, "utf8");
    for (const m of text.matchAll(/\bvars\.([A-Z0-9_]+)/g))
      vars.add(m[1] ?? "");
    for (const m of text.matchAll(/\bsecrets\.([A-Z0-9_]+)/g))
      if (m[1] !== "GITHUB_TOKEN") secrets.add(m[1] ?? "");
  }
  return { vars, secrets };
}

/** Terraform input variables of one root with no default value. */
function requiredInputs(root: string): string[] {
  const names: string[] = [];
  for (const f of filesUnder(
    root,
    (f) => f.endsWith(".tf") && path.dirname(f) === root,
  )) {
    const text = readFileSync(f, "utf8");
    for (const m of text.matchAll(/^variable\s+"([^"]+)"\s*\{/gm)) {
      let depth = 1;
      let i = m.index + m[0].length;
      while (depth > 0 && i < text.length) {
        if (text[i] === "{") depth++;
        else if (text[i] === "}") depth--;
        i++;
      }
      const body = text.slice(m.index + m[0].length, i);
      if (!/^\s*default\s*=/m.test(body)) names.push(m[1] ?? "");
    }
  }
  return names;
}

const pairs = DISCIPLINES.flatMap((d) =>
  INFRA_STACKS[d].map((t) => ({ d, t })),
);

describe("tutorials", () => {
  it("exist for every published stack, and nowhere else", () => {
    const found = filesUnder(
      path.join(CATALOG, "infrastructure"),
      (f) => path.basename(f) === "TUTORIAL.md",
    )
      .map((f) =>
        path.relative(path.join(CATALOG, "infrastructure"), path.dirname(f)),
      )
      .sort();
    expect(found).toEqual(pairs.map(({ d, t }) => `${d}/${t}`).sort());
  });

  describe.each(pairs)("$d/$t", ({ d, t }) => {
    const stackDir = path.join(CATALOG, "infrastructure", d, t);
    const pipelineDir = path.join(CATALOG, "pipelines", d, t);
    const file = path.join(stackDir, "TUTORIAL.md");
    const source = existsSync(file) ? readFileSync(file, "utf8") : "";
    const workflows = [...workflowsOf(stackDir), ...workflowsOf(pipelineDir)];

    it("opens and closes with the standard blocks, in order", () => {
      const positions = MARKERS.map((m) => source.indexOf(m));
      expect(
        positions.filter((p) => p === -1),
        "missing markers",
      ).toEqual([]);
      expect(positions).toEqual([...positions].sort((a, b) => a - b));
    });

    // Every tutorial creates private repositories and relies on settings
    // GitHub gates by plan (environments, required reviewers, rulesets, code
    // owners, merge queues). A real run on GitHub Free stopped there, so §1
    // must say which plan is needed, before §2 creates the repository.
    it("states the GitHub plan it needs, in §1, before any repository is created", () => {
      const plan = source.indexOf("**GitHub plan");
      const section1 = source.indexOf("## 1. Before you start");
      const section2 = source.indexOf("## 2.");
      expect(source).toContain("--private");
      expect(plan, "no **GitHub plan** paragraph").toBeGreaterThan(section1);
      expect(section1).toBeGreaterThan(-1);
      expect(plan).toBeLessThan(section2);
    });

    it("names every variable and secret its workflows read", () => {
      const { vars, secrets } = namesRead(workflows);
      const missing = [...vars, ...secrets].filter(
        (name) => !source.includes(`\`${name}\``),
      );
      expect(missing).toEqual([]);
    });

    it("names every required Terraform input that no workflow supplies", () => {
      const supplied = new Set(
        workflows.flatMap((f) =>
          [...readFileSync(f, "utf8").matchAll(/\bTF_VAR_([a-z0-9_]+)/g)].map(
            (m) => m[1] ?? "",
          ),
        ),
      );
      const meta = parse(
        readFileSync(path.join(stackDir, "catalog.yaml"), "utf8"),
      ) as { roots: string[] };
      const missing = meta.roots.flatMap((root) =>
        requiredInputs(path.join(stackDir, root))
          .filter((name) => !supplied.has(name) && !source.includes(name))
          .map((name) => `${root}: ${name}`),
      );
      expect(missing).toEqual([]);
    });

    it("links only to files that exist", () => {
      const prose = source.replace(/```[\s\S]*?```/g, "");
      const broken = [
        ...prose.matchAll(/\]\((?!https?:|#|mailto:)([^)#\s]+)(?:#[^)]*)?\)/g),
      ]
        .map((m) => m[1] ?? "")
        .filter((target) => !existsSync(path.resolve(stackDir, target)));
      expect(broken).toEqual([]);
    });

    it("spells out every acronym it uses", () => {
      expect(undefinedAcronyms(source)).toEqual([]);
    });
  });
});
