/**
 * Two lessons from a real run of DevOps · Startup on Cloud Run.
 *
 * 1. Cloud Run reserves some URL paths that end in "z" (Cloud Run known issues,
 * "Reserved URL paths": https://cloud.google.com/run/docs/known-issues#ah).
 * Its front end answers 404 to them before the container sees the request,
 * so a `/healthz` health check can never pass there. A real run of
 * DevOps · Startup's pipeline failed its smoke test this way.
 *
 *
 * 2. google-github-actions/deploy-cloudrun labels the service
 *    managed-by: github-actions on every deploy, unless skip_default_labels
 *    is set. Terraform labels the same service managed-by: terraform, so
 *    every plan after a deploy showed a change. Each deploy now skips the
 *    default labels and sets only commit-sha.
 *
 * Guarded for (1): every example that deploys to Cloud Run, and the starter service
 * the DevOps tiers deploy (Startup's runs on Cloud Run, and all three share
 * one health path). The Kubernetes and Azure examples are not affected.
 */
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { parse } from "yaml";

const GUARDED = [
  "catalog/starters/node-service",
  "catalog/pipelines/devops",
  "catalog/infrastructure/devops",
  "catalog/pipelines/mlops",
  "catalog/infrastructure/mlops",
];

/** Health-check style paths ending in "z", as Kubernetes popularised them. */
const RESERVED = /\/(healthz|readyz|livez)\b/;

describe("Cloud Run reserved paths", () => {
  it("no example deployed to Cloud Run uses a health path ending in z", () => {
    const files = execFileSync("git", ["ls-files", "-z", "--", ...GUARDED], {
      encoding: "utf8",
    })
      .split("\0")
      .filter(Boolean);
    expect(files.length).toBeGreaterThan(100);
    const offending = files.flatMap((file) =>
      readFileSync(file, "utf8")
        .split("\n")
        .flatMap((line, i) =>
          RESERVED.test(line) &&
          !line.includes("Not `/healthz`") &&
          !line.includes("not `/healthz`")
            ? [`${file}:${String(i + 1)}: ${line.trim()}`]
            : [],
        ),
    );
    expect(offending).toEqual([]);
  });
});

describe("Cloud Run deploys and Terraform's labels", () => {
  interface Step {
    uses?: string;
    with?: Record<string, unknown>;
  }
  interface Workflow {
    jobs?: Record<string, { steps?: Step[] }>;
  }
  const deploys = execFileSync(
    "git",
    ["ls-files", "-z", "--", "catalog/**/.github/workflows/*.yml"],
    { encoding: "utf8" },
  )
    .split("\0")
    .filter(Boolean)
    .flatMap((file) =>
      Object.values((parse(readFileSync(file, "utf8")) as Workflow).jobs ?? {})
        .flatMap((job) => job.steps ?? [])
        .filter((step) =>
          step.uses?.startsWith("google-github-actions/deploy-cloudrun@"),
        )
        .map((step) => ({ file, with: step.with ?? {} })),
    );

  it("finds the Cloud Run deploys", () => {
    expect(deploys.length).toBeGreaterThanOrEqual(3);
  });

  it("leave the managed-by label to Terraform, and keep the commit label", () => {
    const wrong = deploys.filter(
      (d) =>
        d.with.skip_default_labels !== true ||
        d.with.labels !== "commit-sha=${{ github.sha }}",
    );
    expect(wrong.map((d) => d.file)).toEqual([]);
  });
});
