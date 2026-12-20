/**
 * DevSecOps · Enterprise's `github` root restricts every repository of the
 * organisation to GitHub's own actions plus `allowed_action_patterns`. The
 * default list must admit every outside action that the pair's own
 * workflows use (the pipeline, and the stack's Terraform workflow):
 * otherwise applying the root would block the very security workflow it
 * requires.
 */
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const CATALOG = path.resolve(__dirname, "../catalog");
const STACK = path.join(CATALOG, "infrastructure/devsecops/enterprise");
const PIPELINE = path.join(CATALOG, "pipelines/devsecops/enterprise");

function defaultPatterns(): string[] {
  const tf = readFileSync(path.join(STACK, "github/variables.tf"), "utf8");
  const block =
    /variable "allowed_action_patterns" \{[\s\S]*?default = \[([\s\S]*?)\]/.exec(
      tf,
    );
  if (!block) throw new Error("allowed_action_patterns default not found");
  return [...(block[1] ?? "").matchAll(/"([^"]+)"/g)].map((m) => m[1] ?? "");
}

function actionsUsed(dir: string): string[] {
  const wf = path.join(dir, ".github/workflows");
  return readdirSync(wf)
    .filter((f) => /\.ya?ml$/.test(f))
    .flatMap((f) => [
      ...readFileSync(path.join(wf, f), "utf8").matchAll(
        /uses:\s*([\w.-]+\/[\w./-]+)@/g,
      ),
    ])
    .map((m) => m[1] ?? "")
    .filter((a) => !a.startsWith("./"));
}

/** owner/repo[/path]@ref patterns, `*` matching within one path segment. */
function allowed(action: string, patterns: readonly string[]): boolean {
  if (/^(actions|github)\//.test(action)) return true; // GitHub's own: allowed by the policy itself
  return patterns.some((p) => {
    const target = p.split("@")[0] ?? p;
    const re = new RegExp(
      `^${target.replace(/[.+?^${}()|[\]\\]/g, "\\$&").replace(/\*/g, "[^/]*")}$`,
    );
    return re.test(action);
  });
}

describe("DevSecOps · Enterprise action allow-list", () => {
  const patterns = defaultPatterns();

  it("admits every outside action the pipeline and the stack use", () => {
    const used = [
      ...new Set([...actionsUsed(PIPELINE), ...actionsUsed(STACK)]),
    ].sort();
    expect(used.length).toBeGreaterThan(5);
    expect(used.filter((a) => !allowed(a, patterns))).toEqual([]);
  });

  it("lists only exact owner/repo patterns, no owner-wide wildcard", () => {
    expect(patterns.filter((p) => !/^[\w.-]+\/[\w.-]+@\*$/.test(p))).toEqual(
      [],
    );
  });
});
