import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { DISCIPLINES, INFRA_STACKS, PIPELINES } from "../app/catalog/ids";
import {
  howItWorksSteps,
  openingProblems,
  undefinedAcronyms,
} from "./readme-standard";

const CATALOG = path.resolve(__dirname, "../catalog");

/** catalog/<collection>/<discipline>/<tier>/README.md, one per example. */
function catalogueReadmes(): string[] {
  const files: string[] = [];
  for (const collection of ["pipelines", "infrastructure"]) {
    const root = path.join(CATALOG, collection);
    const dirs = (dir: string) =>
      readdirSync(dir, { withFileTypes: true })
        .filter((entry) => entry.isDirectory())
        .map((entry) => entry.name);
    for (const discipline of dirs(root)) {
      for (const tier of dirs(path.join(root, discipline))) {
        const readme = path.join(root, discipline, tier, "README.md");
        if (existsSync(readme)) files.push(readme);
      }
    }
  }
  return files.sort();
}

const GOOD = `# Title

**What this is.** A thing.

**The problem it solves.** A problem.

**How it works**, in three steps:

1. One.
2. Two.
3. Three.

**What you need:** an account. **What you get:** a result.

### How to read this page

| If you want to… | Read |
|---|---|
| Set it up | §6 |

### Words used on this page

| Term | What it means here |
|---|---|
| IAM (Identity and Access Management) role | An identity. |
| Pull request (PR; plural PRs) | A change. |

---

## 1. Section

The IAM role, a PR and two PRs. An OIDC (OpenID Connect) token, a
software bill of materials (SBOM), \`ECR_REPOSITORY\` in code, and HTTPS.
`;

describe("README standard checks", () => {
  it("accepts a page that follows the standard", () => {
    expect(openingProblems(GOOD)).toEqual([]);
    expect(howItWorksSteps(GOOD)).toBe(3);
    expect(undefinedAcronyms(GOOD)).toEqual([]);
  });

  it("reports a missing block and a block placed after the first section", () => {
    const page = GOOD.replace("**The problem it solves.** A problem.\n", "")
      .replace("**What this is.** A thing.\n", "")
      .replace("## 1. Section", "## 1. Section\n\n**What this is.** Late.");
    expect(openingProblems(page)).toEqual([
      "missing before the first section: **What this is.**",
      "missing before the first section: **The problem it solves.**",
    ]);
  });

  it("reports blocks out of order", () => {
    const page = GOOD.replace("**What this is.** A thing.\n\n", "").replace(
      "### How to read this page",
      "**What this is.** A thing.\n\n### How to read this page",
    );
    expect(openingProblems(page)).toContain(
      "out of order: **The problem it solves.**",
    );
  });

  it("does not count an acronym in brackets without its expansion as defined", () => {
    const page = `${GOOD}\nThe service (KMS key) and the (CRD schema).\n`;
    expect(undefinedAcronyms(page)).toEqual(["CRD", "KMS"]);
  });

  it("does not count an acronym followed by another acronym in brackets", () => {
    // "(AWS)" alone is trusted as following its expansion: the check cannot
    // tell an expansion from other words, so review still matters there.
    expect(undefinedAcronyms(`${GOOD}\nRuns on EKS (AWS).\n`)).toEqual(["EKS"]);
  });
});

describe("every catalogue README follows the standard", () => {
  const files = catalogueReadmes();

  it("finds the README of every published example", () => {
    const published = DISCIPLINES.reduce(
      (n, d) => n + PIPELINES[d].length + INFRA_STACKS[d].length,
      0,
    );
    expect(files).toHaveLength(published);
  });

  for (const file of files) {
    const name = path.relative(CATALOG, file);
    const source = readFileSync(file, "utf8");

    it(`${name}: opens with what, why, how, a reading guide and a glossary`, () => {
      expect(openingProblems(source)).toEqual([]);
    });

    it(`${name}: explains how it works in three to six steps`, () => {
      const steps = howItWorksSteps(source);
      expect(steps).toBeGreaterThanOrEqual(3);
      expect(steps).toBeLessThanOrEqual(6);
    });

    it(`${name}: spells out every acronym it uses`, () => {
      expect(undefinedAcronyms(source)).toEqual([]);
    });
  }
});
