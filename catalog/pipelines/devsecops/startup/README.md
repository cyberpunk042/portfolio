# DevSecOps — Startup: free security gates that work on any repository

**What this is.** One GitHub Actions workflow that runs four free security scanners on every pull request and blocks the merge if the change adds a security problem. It works on private repositories without paying for GitHub's security add-on.

**The problem it solves.** Small teams have no security specialist, yet the same four mistakes keep reaching production:

- a password or key committed to the code;
- code that lets an attacker inject commands or queries;
- a library with a known vulnerability;
- cloud or container settings that leave something open.

GitHub's own scanners for these cost extra on private repositories. And a first scan of an existing codebase usually finds dozens of old issues; if every pull request were blocked until all of them were fixed, the team would switch the check off within a week.

**How it works**, in three steps:

1. **Four scanners run side by side** on each pull request: Gitleaks looks for secrets in the new commits, Semgrep looks for dangerous code patterns, OSV-Scanner looks up every library version in a public vulnerability database, and Trivy checks Dockerfiles, Kubernetes and Terraform files for insecure settings.
2. **Only new problems block.** Gitleaks reads only the pull request's commits, and Semgrep and OSV-Scanner compare the pull request with the code it starts from, so they fail only on what the change adds; older problems are reported, not blocked. Trivy is the exception: it checks every configuration file each time, so an existing HIGH or CRITICAL setting must be fixed or explicitly accepted (§7) once, when you adopt the pipeline.
3. **One check decides.** A final job, `security-gate`, passes only if all four scanners passed. It is the only check `main` requires, so adding a scanner later never means changing the branch rules. Once a week, a scheduled run scans the whole repository and its full history, and lists every known issue: that list is your security backlog.

**What you need:** a GitHub repository on any plan and the four setup steps in §6. Nothing to install on a server and no account to create. **What you get:** new secrets, injectable code, vulnerable libraries and insecure configuration stopped before they merge, and a weekly list of the older issues to pay down at your own pace.

> **Size:** 1–15 engineers, no security team.
> **Goal:** stop the four most common self-inflicted security problems at the pull request: leaked secrets, injectable code, known-vulnerable dependencies, and insecure infrastructure configuration.
> **Cost:** €0. Every tool is open source; nothing requires GitHub's paid Code Security add-on, **even on a private repository**.

One workflow, [`.github/workflows/security.yml`](./.github/workflows/security.yml), four scanners, one required check.


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your team | §1, then §9 |
| See what runs, and when | §2 |
| Understand what each scanner does and what makes it fail | §3 |
| Know how the pipeline itself is protected | §4 |
| Set it up | §5, then §6 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/devsecops/startup/TUTORIAL.md) |
| Handle a finding, a false alarm or an accepted risk | §7 |
| Know why free tools were chosen over GitHub's paid ones | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| Pull request (PR; plural PRs) | A proposed change to `main`, reviewed and checked before it is merged. |
| CI (continuous integration) | Checking every change automatically as soon as it is proposed. |
| Secret | A password, API key or token. Once committed, it stays in Git history even if deleted later, so it must be replaced (rotated), not just removed. |
| SAST (static application security testing) | Reading source code, without running it, to find dangerous patterns such as user input built into a database query. Here, Semgrep. |
| Semgrep severities: ERROR (blocks), WARNING (shown only), INFO (shown only) | How serious a Semgrep rule says a finding is. Only ERROR fails the pull request; the others appear as notes on the changed lines. |
| OSV (Open Source Vulnerabilities) | A free public database of known vulnerabilities in open-source libraries, used by OSV-Scanner. |
| CVE (Common Vulnerabilities and Exposures), GHSA (GitHub Security Advisory) | Identifiers for a published vulnerability. The same problem often has several, called aliases. |
| CVSS (Common Vulnerability Scoring System) | A 0–10 score of how severe a vulnerability is. |
| IaC (infrastructure as code) | Infrastructure described in files, such as Terraform, Kubernetes YAML or a Dockerfile, so it can be reviewed and scanned like code. |
| Trivy severities: CRITICAL (blocks), HIGH (blocks) | Trivy's two most serious levels. Lower levels are reported but do not fail the job. |
| Baseline, merge base | The commit a pull request starts from. Scanning it too lets the pipeline report only what the pull request adds. |
| Required check, ruleset | A ruleset is a set of GitHub rules on `main`; a required check must pass before anything merges. Here, only `security-gate`. |
| Dependabot | GitHub's free service that alerts on vulnerable libraries and opens pull requests that update them. |
| Pinned to a SHA (Secure Hash Algorithm digest) | An action or download identified by its fingerprint instead of a version name, so it cannot be swapped for something else. |
| SARIF (Static Analysis Results Interchange Format) | The file format scanners use to send findings to GitHub's Security tab. That tab needs the paid add-on on private repositories, so this tier does not use it. |
| SBOM (software bill of materials; plural SBOMs), DAST (dynamic application security testing) | An SBOM lists everything inside a built image. DAST attacks the running application to find flaws. Both arrive at the next tier. |
| AWS (Amazon Web Services), S3 (Simple Storage Service) | Used in examples: an AWS-style key, a public S3 storage bucket. |
| UTC (Coordinated Universal Time) | The time zone of the weekly schedule. |

---

## 1. Who this is for

| You are… | This tier fits when… | Move up when… |
|---|---|---|
| A small team on GitHub Free or Team | You want real security gates today without a budget line | You ship containers to production and need to know what is inside them (→ [Scale-up](../scaleup/README.md)) |
| A team with private repositories | Code scanning and Dependency Review are paid on private repos, and you want equivalents | A customer questionnaire asks for SBOMs, signed images or DAST |

**Why "gate on what the PR introduces"?** A first scan of an existing codebase usually finds dozens of issues. If every PR were blocked until all of them were fixed, the team would disable the check within a week. This pipeline blocks **new** problems and reports **existing** ones (weekly run, Dependabot alerts), so the backlog can be paid down deliberately.

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  E[PR / push / weekly] --> S[secrets<br/>Gitleaks]
  E --> A[sast<br/>Semgrep CE]
  E --> D[dependencies<br/>OSV-Scanner]
  E --> I[iac<br/>Trivy config]
  S & A & D & I --> G[security-gate]
```

| Event | secrets | sast | dependencies | iac |
|---|---|---|---|---|
| `pull_request` | PR commits | findings **introduced** (baseline = merge base) | vulnerabilities **introduced** (base vs head) | whole tree, HIGH+ fails |
| `push` to `main` | pushed commits | all findings, ERROR fails | full inventory, **reported** | whole tree |
| `schedule` (Mon 06:23 UTC) / manual | **full history** | all findings | full inventory, reported | whole tree |

---

## 3. Job-by-job walkthrough

### 3.1 `secrets` — Gitleaks

- The binary is downloaded from the release and **verified against a pinned SHA-256** before it runs. A compromised download fails the job instead of scanning your code.
- Scans the *commits of the event* (`--log-opts base..HEAD`), so a secret added and then deleted in the same PR is still caught: it is in the history.
- `--redact` keeps secret values out of logs.
- [`.gitleaks.toml`](./.gitleaks.toml) extends the default rules and allowlists `testdata/` and snapshot files. Keep allowlists narrow and commented.
- **If it fires:** rotate the secret *first*, then remove it. Removing it from the branch does not un-leak it.

Verified locally: a planted AWS-style key is detected in a PR range (exit 1), correctly excluded when outside the range (exit 0), and found by a full-history scan; the allowlist ignores the same key under `testdata/`.

### 3.2 `sast` — Semgrep Community Edition

- Rules: the `p/default` registry pack, plus your own rules in `.semgrep/` if present.
- On PRs, `--baseline-commit <merge-base>` makes Semgrep report only findings that the PR adds.
- Gate: any **ERROR**-severity finding fails; WARNING/INFO become annotations on the PR diff, without failing.
- `--metrics=off`: no telemetry from your CI.

Why not CodeQL here? CodeQL is excellent and free on **public** repositories; on private ones it needs GitHub Code Security. If you have it, add CodeQL. The [Scale-up](../scaleup/README.md) tier shows both engines side by side.

### 3.3 `dependencies` — OSV-Scanner, diffed

```text
PR:    scan HEAD → head.json
       git worktree at merge-base → scan → base.json
       scripts/osv-new-vulns.sh base.json head.json   → fail only on NEW findings
main:  scan HEAD → report full inventory in the job summary (warning, not failure)
```

[`scripts/osv-new-vulns.sh`](./scripts/osv-new-vulns.sh) treats a vulnerability as new only if **none of its aliases** (CVE, GHSA…) was already reported for the same package on the base. Concretely:

| Change in the PR | Result |
|---|---|
| Adds a package with a known vulnerability | ❌ fails, annotated on the lockfile, summary table with CVSS |
| Bumps a package but the same advisory still applies | ✅ not new |
| Advisory re-published under another ID (alias overlap) | ✅ not new |
| Removes vulnerable packages | ✅ |
| Report missing or not OSV JSON | ⛔ exit 2: tool failures never pass silently |

All five cases were exercised locally with synthetic OSV reports that follow the v2.7.1 result model (`results[].packages[].groups[].{ids,aliases,max_severity}`).

OSV-Scanner's own exit code `1` means "vulnerabilities found" and is treated as a result. Any other non-zero code is a tool failure and fails the job.

### 3.4 `iac` — Trivy misconfiguration scan

`trivy config` checks Dockerfiles, Kubernetes YAML, Helm charts, Terraform, CloudFormation and more against Trivy's built-in policies. HIGH and CRITICAL fail the job. Typical catches include a container running as root, a public S3 bucket, a security group open to `0.0.0.0/0`, and a missing `USER` in a Dockerfile.

### 3.5 `security-gate`

Runs with `if: always()` and fails unless every scanner job succeeded. Branch protection requires only this check, so adding a scanner later never means editing rulesets.

---

## 4. Security of the pipeline itself

| Concern | Control |
|---|---|
| Token abuse | `permissions: {}` at the top; every job has `contents: read` only. No job can write anything. |
| Compromised action | Actions pinned to commit SHAs (`actions/checkout`, `aquasecurity/trivy-action`). |
| Compromised scanner download | Gitleaks and OSV-Scanner verified by SHA-256; Semgrep pinned to an exact version. |
| Fork PRs | Safe by construction: no secrets, no write permissions, nothing to steal. |

---

## 5. Repository contract

Nothing mandatory. The scanners discover what is there: lockfiles of any OSV-supported ecosystem, source code in any Semgrep-supported language, and any IaC or Dockerfile. Optional files:

| File | Effect |
|---|---|
| `.gitleaks.toml` | Custom rules and allowlists |
| `.semgrep/` | Your own Semgrep rules |

---

## 6. One-time setup

1. Copy `.github/workflows/security.yml`, `scripts/osv-new-vulns.sh`, `.gitleaks.toml` and `.github/dependabot.yml`.
2. *Settings → Code security*: enable **Dependabot alerts** and **Dependabot security updates** (free on all plans).
3. Ruleset on `main`: require a pull request and the **`security-gate`** check.
4. Run the workflow manually once and read the weekly-style report: that is your security backlog.

---

## 7. Operating it

| Situation | What to do |
|---|---|
| Secret detected | Rotate it now; then remove it from the code (and from history if the repository may become public). |
| Semgrep false positive | Add `# nosemgrep: <rule-id>` on the line with a short reason, or tune the rule in `.semgrep/`. Reviewers see the suppression in the diff. |
| New vulnerable dependency with no fix | Choose another package, or accept the risk explicitly: add it to `osv-scanner.toml` `[[IgnoredVulns]]` with `ignoreUntil` and a `reason`. |
| Trivy finding you accept | Add the check ID to `.trivyignore` with a comment. Revisit monthly. |
| Weekly report grows | Dependabot security updates open the fix PRs; merge them. |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| Free tools gating on exit codes | CodeQL + Dependency Review + SARIF | Works on private repos without a paid add-on. Trade-off: no Security tab dashboard. |
| Block only new issues on PRs | Block on any issue | Keeps the gate enabled; the backlog is visible weekly. |
| One workflow | Reusable workflow per scanner | Four jobs fit on a screen. Reusable workflows arrive with more teams ([Scale-up](../scaleup/README.md)). |
| Weekly full-history secrets scan | PR-only | Catches anything committed before the gate existed, or pushed around it. |

---

## 9. When to move to the next tier

- You build **container images**, so scan them, generate SBOMs and sign them.
- More than one team: shared, versioned **reusable security workflows**.
- You have GitHub Code Security, or public repositories: add **CodeQL** and the **Security tab**.
- You expose a web application, so add **DAST**.
- You want to audit the **workflows themselves** (zizmor).

---

## 10. Validation and known limitations

**Validated:**

- `actionlint` 1.7.12 (with `shellcheck` on every `run:` block), `shellcheck` 0.11.0, `zizmor` 1.33.1 offline with no findings, and all actions SHA-pinned.
- Gitleaks 8.30.1 invocation and config tested locally (§3.1).
- `osv-new-vulns.sh` tested on five scenarios (§3.3).
- Tool versions and checksums are the ones verified for the [Enterprise](../enterprise/README.md) reference pipeline.

**Run end to end** on 2026-12-21, in [cyberpunk042/devsecops-startup-demo](https://github.com/cyberpunk042/devsecops-startup-demo), by following the [tutorial](../../../infrastructure/devsecops/startup/TUTORIAL.md). Semgrep, Gitleaks, OSV-Scanner, Trivy and `security-gate` all passed on the first manual run and on each of the 8 runs that followed (4 pull requests, 4 pushes to `main`). The repository ruleset required `security-gate` before every merge. The demo has no application, so the scanners covered its workflows, scripts and Terraform. That run tested the wiring, not detection on vulnerable code; the local tests above cover detection. Dependabot's `npm` placeholder failed (`/package.json not found`), so the tutorial now says to replace or delete it.

**Limitations:**

- Semgrep is installed from PyPI by exact version, not by hash. Pin with `pip install --require-hashes` and a lock file if your threat model requires it.
- The base-vs-head OSV comparison doubles the scan time of that job on PRs; it is still typically under a minute.
- No container image scanning; see [Scale-up](../scaleup/README.md).

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/security.yml`](./.github/workflows/security.yml) | The four scanners and the gate |
| [`scripts/osv-new-vulns.sh`](./scripts/osv-new-vulns.sh) | Base-vs-head OSV comparison with annotations and summary |
| [`.gitleaks.toml`](./.gitleaks.toml) | Default rules + narrow fixture allowlist |
| [`.github/dependabot.yml`](./.github/dependabot.yml) | Weekly grouped version updates with a cooldown |
