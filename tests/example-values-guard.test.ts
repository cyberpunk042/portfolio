/**
 * The infrastructure examples ship with example values (an e-mail at
 * example.com, a GitHub App ID, an SSO group ID, @ORG in CODEOWNERS). Each
 * one carries an `# EXAMPLE` comment, and the example's apply job refuses
 * to run while any is left. These tests keep the three parts in step:
 * the markers, the guard in the workflow, and the README's list.
 */
import { spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { parse } from "yaml";

const INFRA = path.resolve(__dirname, "../catalog/infrastructure");
const GUARD = "No example values left";
const MARKER = "# EXAMPLE";
const ORG = "@ORG/";
const CREDENTIAL_ACTIONS = [
  "aws-actions/configure-aws-credentials",
  "google-github-actions/auth",
  "azure/login",
];

interface Step {
  name?: string;
  uses?: string;
  run?: string;
  env?: Record<string, string>;
  "working-directory"?: string;
}

/** catalog/infrastructure/<discipline>/<tier>, as "discipline/tier". */
function examples(): string[] {
  const dirs = (dir: string) =>
    readdirSync(dir, { withFileTypes: true })
      .filter((entry) => entry.isDirectory())
      .map((entry) => entry.name);
  return dirs(INFRA).flatMap((discipline) =>
    dirs(path.join(INFRA, discipline)).map((tier) => `${discipline}/${tier}`),
  );
}

/** Every file under dir, except Terraform's working directories. */
function files(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory())
      return entry.name === ".terraform" ? [] : files(full);
    return [full];
  });
}

/** A line the guard matches. */
interface Marked {
  /** Path inside the example, with "/" separators. */
  file: string;
  text: string;
}

/** The lines the guard matches. Tests are fixtures, not settings. */
function markedLines(example: string): Marked[] {
  const root = path.join(INFRA, example);
  return files(root).flatMap((full) => {
    const file = path.relative(root, full).split(path.sep).join("/");
    const isSetting =
      /\.(tf|tfvars)$/.test(file) && !file.split("/").includes("tests");
    const isOwners = path.basename(file) === "CODEOWNERS";
    if (!isSetting && !isOwners) return [];
    return readFileSync(full, "utf8")
      .split("\n")
      .filter((text) =>
        isSetting ? text.includes(MARKER) : text.includes(ORG),
      )
      .map((text) => ({ file, text }));
  });
}

/** The steps of every job named `apply` in the example's workflows. */
function applyJobs(
  example: string,
): { workflow: string; steps: Step[]; keylessAzure: boolean }[] {
  const dir = path.join(INFRA, example, ".github/workflows");
  if (!existsSync(dir)) return [];
  return readdirSync(dir)
    .filter((name) => name.endsWith(".yml"))
    .flatMap((name) => {
      const doc = parse(readFileSync(path.join(dir, name), "utf8")) as {
        env?: Record<string, string>;
        jobs?: Record<string, { env?: Record<string, string>; steps?: Step[] }>;
      };
      const apply = doc.jobs?.apply;
      // With ARM_USE_OIDC, Terraform's Azure providers and backend request
      // the OIDC token themselves: there is no sign-in action to look for.
      const keylessAzure =
        String({ ...doc.env, ...apply?.env }.ARM_USE_OIDC) === "true";
      return apply?.steps
        ? [{ workflow: name, steps: apply.steps, keylessAzure }]
        : [];
    });
}

/** Runs a guard script the way GitHub Actions runs `run:` (bash -e). */
function runGuard(script: string, files: Record<string, string>) {
  const cwd = mkdtempSync(path.join(os.tmpdir(), "guard-"));
  for (const [rel, content] of Object.entries(files)) {
    mkdirSync(path.dirname(path.join(cwd, rel)), { recursive: true });
    writeFileSync(path.join(cwd, rel), content);
  }
  return spawnSync("bash", ["-e", "-c", script], {
    cwd,
    env: { ...process.env, ROOT: "root" },
    encoding: "utf8",
  });
}

const guarded = examples().filter((example) => markedLines(example).length > 0);

describe("example values", () => {
  it("are present in the examples that need a company's own values", () => {
    // If this list changes, the README's "Values to replace" must change with it.
    expect(guarded).toEqual([
      "devops/enterprise",
      "devops/scaleup",
      "devsecops/enterprise",
      "devsecops/scaleup",
      "devsecops/startup",
      "llmops/enterprise",
      "llmops/scaleup",
      "mlops/enterprise",
    ]);
  });

  it("are never matched by a comment-only line, which no edit could clear", () => {
    const offenders = examples().flatMap((example) =>
      markedLines(example)
        .filter(({ text }) => text.trimStart().startsWith("#"))
        .map(({ file, text }) => `${example}/${file}: ${text}`),
    );
    expect(offenders).toEqual([]);
  });

  describe.each(guarded)("%s", (example) => {
    it("is refused by every apply job before any credential and before the apply", () => {
      const jobs = applyJobs(example);
      expect(jobs.length).toBeGreaterThan(0);
      for (const { workflow, steps, keylessAzure } of jobs) {
        const guard = steps.findIndex((step) => step.name === GUARD);
        // The first step that can hold a credential: a sign-in action or,
        // for keyless Azure, the first Terraform command that talks to Azure
        // (init, which reads the remote state).
        const credential = steps.findIndex(
          (step) =>
            CREDENTIAL_ACTIONS.some((action) =>
              step.uses?.startsWith(action),
            ) ||
            (keylessAzure && /\bterraform\b.*\binit\b/.test(step.run ?? "")),
        );
        expect(
          credential,
          `${workflow}: credential step`,
        ).toBeGreaterThanOrEqual(0);
        const apply = steps.findIndex((step) =>
          /terraform apply/.test(step.run ?? ""),
        );
        expect(guard, `${workflow}: guard step`).toBeGreaterThanOrEqual(0);
        expect(guard, `${workflow}: guard before credentials`).toBeLessThan(
          credential,
        );
        expect(guard, `${workflow}: guard before apply`).toBeLessThan(apply);
        // It must read the directory that is applied, not another one: the
        // ROOT it scans is the apply step's working directory, verbatim.
        const scanned = steps[guard]?.env?.ROOT ?? "infra";
        expect(scanned, `${workflow}: guard scans the applied root`).toBe(
          steps[apply]?.["working-directory"],
        );
        if (!steps[guard]?.env?.ROOT) {
          expect(steps[guard]?.run, `${workflow}: literal root`).toContain(
            ` ${scanned} `,
          );
        }
      }
    });

    it("is listed, file by file, in the README's 'Values to replace'", () => {
      const readme = readFileSync(
        path.join(INFRA, example, "README.md"),
        "utf8",
      );
      const section = readme
        .split("### Values to replace")[1]
        ?.split(/\n##+ /)[0];
      expect(section, "README section 'Values to replace'").toBeDefined();
      const marked = new Set(markedLines(example).map(({ file }) => file));
      for (const file of marked) {
        expect(section, `${file} in 'Values to replace'`).toContain(file);
      }
    });
  });
});

describe("the guard step", () => {
  const scripts = guarded.flatMap((example) =>
    applyJobs(example).map(({ workflow, steps }) => ({
      where: `${example}/${workflow}`,
      // The Startup workflow names its single root, infra/, directly.
      root: steps
        .find((step) => step.name === GUARD)
        ?.run?.includes('"${ROOT}"')
        ? "root"
        : "infra",
      script: steps.find((step) => step.name === GUARD)?.run ?? "",
    })),
  );

  it.each(scripts)("$where refuses a marked value", ({ root, script }) => {
    const result = runGuard(script, {
      [`${root}/terraform.tfvars`]:
        'alert_emails = ["security@example.com"] # EXAMPLE\n',
      ".github/CODEOWNERS": "* @acme/platform-team\n",
    });
    expect(result.status).toBe(1);
    expect(result.stdout).toContain("::error::");
  });

  it.each(scripts)("$where refuses @ORG in CODEOWNERS", ({ root, script }) => {
    const result = runGuard(script, {
      [`${root}/main.tf`]: 'locals { url = "https://app.acme.io" }\n',
      ".github/CODEOWNERS": "* @ORG/platform-team\n",
    });
    expect(result.status).toBe(1);
  });

  it.each(scripts)("$where accepts replaced values", ({ root, script }) => {
    const result = runGuard(script, {
      [`${root}/terraform.tfvars`]: 'alert_emails = ["security@acme.io"]\n',
      [`${root}/tests/x.tftest.hcl`]:
        "# fixtures are not settings, but the guard reads *.tf only\n",
      ".github/CODEOWNERS": "* @acme/platform-team\n",
    });
    expect(result.status).toBe(0);
  });

  it.each(scripts)(
    "$where accepts an example without CODEOWNERS",
    ({ root, script }) => {
      const result = runGuard(script, { [`${root}/main.tf`]: "locals {}\n" });
      expect(result.status).toBe(0);
    },
  );
});
