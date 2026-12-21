/**
 * Cloud Run reserves some URL paths that end in "z" (Cloud Run known issues,
 * "Reserved URL paths": https://cloud.google.com/run/docs/known-issues#ah).
 * Its front end answers 404 to them before the container sees the request,
 * so a `/healthz` health check can never pass there. A real run of
 * DevOps · Startup's pipeline failed its smoke test this way.
 *
 * Guarded: every example that deploys to Cloud Run, and the starter service
 * the DevOps tiers deploy (Startup's runs on Cloud Run, and all three share
 * one health path). The Kubernetes and Azure examples are not affected.
 */
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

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
