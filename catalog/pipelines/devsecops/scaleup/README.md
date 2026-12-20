# DevSecOps — Scale-up: two SAST engines, scanned-equals-shipped images and DAST on staging

**What this is.** A set of shared security workflows for a company with several teams and a first security engineer. Every pull request is scanned for secrets, dangerous code, vulnerable or badly licensed libraries, and unsafe workflow files. Every container image is scanned before it is published, and the image that is published, signed and described is exactly the one that was scanned. After each deployment to staging, the running application is probed for common web weaknesses.

**The problem it solves.** With several teams, each copies and edits its own security configuration until nobody knows which checks run where. Customers and auditors start asking which images are in production, what is inside them, and who built them. And a scan of the source code says nothing about the container that actually ships, or about how the running site behaves. The [Startup](../startup/README.md) tier, built from free command-line tools, does not answer these questions.

**How it works**, in four steps:

1. **One entry workflow, shared building blocks.** [`devsecops.yml`](./.github/workflows/devsecops.yml) calls one reusable workflow per kind of scan, so every team runs the same reviewed checks. Results go to GitHub's Security tab, and a single `security-gate` check decides whether a pull request may merge.
2. **Code, libraries and workflows.** Two code scanners, CodeQL and Semgrep, look for dangerous patterns; Gitleaks looks for secrets. Dependency Review blocks a pull request that adds a vulnerable library or a forbidden licence. zizmor checks the workflow files themselves for unsafe patterns.
3. **Scan what you ship.** The container image is built once into a file. Every scanner reads that file. On `main`, that same file is pushed to the registry, the pipeline checks that the pushed fingerprint equals the scanned one, then signs the image and attaches its list of contents, without any stored signing key.
4. **Test the running application.** When a deployment to staging succeeds, ZAP visits the site without attacking it and fails on a short list of serious findings, such as missing security headers or unsafe cookies.

**What you need:**

- GitHub's Code Security add-on on private repositories (public repositories have it free);
- a service with a `Dockerfile` at the root (the example one is for Node.js);
- a deployment pipeline that records a GitHub deployment to `staging` (§5, §6).

**What you get:** the same security checks in every team, findings in one place, images whose scan, contents list and signature all refer to the same bytes, and a first test of the live application.

> **Size:** 15–150 engineers, several teams, a first security engineer or a part-time security champion.
> **Goal:**
> - Shared, reviewed security workflows instead of each team's own.
> - Results in the GitHub Security tab.
> - Container images whose scan, SBOM and signature all refer to the **same bytes**.
> - A first dynamic test of the running application.
>
> **Assumes:** GitHub Code Security on private repositories (code scanning, Dependency Review). Without it, start from [Startup](../startup/README.md).

What changes from [Startup](../startup/README.md):
- Each scan category moves into a **reusable workflow**, and SAST gets a **second engine** (CodeQL).
- Findings go to **code scanning** (SARIF), and PRs get **Dependency Review**.
- The workflows themselves are audited with **zizmor**.
- Container images are **scanned, SBOM'd, signed and attested**, and staging gets a **ZAP baseline** after each deployment.


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your company | §1, then §9 |
| See what runs, and when | §2 |
| Understand each scan and what makes it fail | §3 |
| Know how the pipeline itself is protected | §4 |
| Set it up | §5, then §6 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/devsecops/scaleup/TUTORIAL.md) |
| Handle findings and false alarms | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| Pull request (PR; plural PRs) | A proposed change to `main`, reviewed and checked before it is merged. |
| CI (continuous integration), CD (continuous delivery) | CI checks every change automatically; CD deploys it. The CD pipeline itself is not part of this example: it only has to deploy to `staging`. |
| Reusable workflow | A workflow other workflows call, like a function. Here, `_code-scan.yml`, `_dependencies.yml` and `_container.yml`. |
| GitHub Code Security, code scanning, Security tab | GitHub's paid security add-on (free on public repositories). Code scanning collects findings from any scanner and shows them in the repository's Security tab. |
| SARIF (Static Analysis Results Interchange Format) | The file format scanners use to send findings to code scanning. |
| SAST (static application security testing) | Reading source code, without running it, to find dangerous patterns. Here, CodeQL and Semgrep. |
| Semgrep severity: ERROR (blocks) | Semgrep's highest level. Only ERROR findings fail the job; the rest are reported. |
| SCA (software composition analysis) | Checking the libraries you depend on for known vulnerabilities and licences. Here, Dependency Review and OSV-Scanner. |
| OSV (Open Source Vulnerabilities), CVE (Common Vulnerabilities and Exposures) | OSV is a free public database of vulnerabilities in open-source libraries; a CVE is the usual identifier of one vulnerability. |
| zizmor | A scanner for GitHub Actions workflow files: it finds patterns that let an attacker run code or steal a token through the pipeline. |
| OCI (Open Container Initiative) archive | A container image saved as a single file. Building into a file is what lets every scanner, and the push, use exactly the same bytes. |
| Digest | An image's fingerprint (`sha256:…`). The same digest means the same bytes. |
| SBOM (software bill of materials) | The list of every package inside an image, produced here by Syft in CycloneDX format. |
| Keyless signing, cosign, OIDC (OpenID Connect) | cosign signs the image using a short-lived certificate issued for this workflow's identity, proved with GitHub's OIDC token, so there is no signing key to store or leak. |
| Attestation | A signed statement attached to an image, here its SBOM, that anyone can verify. |
| GHCR (GitHub Container Registry) | GitHub's registry for container images, `ghcr.io`. |
| DAST (dynamic application security testing), ZAP (Zed Attack Proxy) | DAST tests the running application from the outside. ZAP is the open-source tool that does it; its *baseline* scan only observes and never sends attacks. |
| ZAP rule outcomes: FAIL (breaks the build), WARN (reported), IGNORE (dropped) | Set per rule in [`.zap/rules.tsv`](./.zap/rules.tsv). |
| HSTS (HTTP Strict Transport Security), CSP (Content Security Policy) | Two response headers ZAP checks: HSTS makes browsers use HTTPS only; CSP limits which scripts a page may run. |
| Licences: AGPL (Affero General Public License), SSPL (Server Side Public License) | Licences the dependency review denies, because of the obligations they place on your own code. |
| CVEs (Common Vulnerabilities and Exposures) | Identifiers of published vulnerabilities. |

---

## 1. Who this is for

| Signal | Answer in this tier |
|---|---|
| Teams copy each other's security YAML and drift | Reusable `_code-scan.yml`, `_dependencies.yml`, `_container.yml` |
| "Which images are in production and are they vulnerable?" | SBOM attested on every image; Trivy SARIF in the Security tab |
| "Is this image really what CI built?" | Keyless cosign signature tied to this repository's workflow identity |
| A pen test found missing security headers | ZAP baseline on staging fails on exactly those rules |
| Someone wrote `${{ github.event.pull_request.title }}` in a `run:` | zizmor finds template injection, dangerous triggers, over-broad tokens |

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  subgraph O[devsecops.yml · PR / push / weekly]
    C[code<br/>Gitleaks · CodeQL · Semgrep] --> G[security-gate]
    D[dependencies<br/>Dependency Review · OSV] --> G
    W[workflows<br/>zizmor] --> G
    K[container<br/>scan → push · sign · attest] --> G
  end
  DEP[CD deploys to staging] -->|deployment_status| Z[dast.yml<br/>ZAP baseline]
```

| Event | code | dependencies | workflows | container: scan | container: publish |
|---|---|---|---|---|---|
| `pull_request` | ✅ diff-aware Semgrep, PR-range Gitleaks | ✅ Review + OSV | ✅ | ✅ | — |
| `push` to `main` | ✅ | ✅ OSV | ✅ | ✅ | ✅ push, sign, attest |
| `schedule` (weekly) | ✅ full-history Gitleaks | ✅ OSV | ✅ | ✅ (new CVEs in unchanged images) | — |

---

## 3. Job-by-job walkthrough

### 3.1 `_code-scan.yml` — secrets and SAST

| Job | Detail |
|---|---|
| `gitleaks` | Checksum-verified binary, event-range scan (full history on schedule), SARIF → `secrets-gitleaks` |
| `codeql` | Matrix over `codeql-languages` (here `javascript-typescript` and `actions`; the latter analyses workflow files), `build-mode: none`, `security-extended` queries |
| `semgrep` | `p/default` + `p/owasp-top-ten` (+ `.semgrep/`), diff-aware on PRs, SARIF → `sast-semgrep`, **fails on ERROR severity** |

**Why two SAST engines?** They find different things. CodeQL does inter-procedural data-flow (taint from request to sink across files). Semgrep is fast, readable pattern matching that your own engineers can extend in minutes, for example "never call our internal `rawQuery()`". Overlap is small in practice.

CodeQL results gate through **code scanning merge protection** (ruleset → *Require code scanning results*), not through the job's exit code. Configure it to block on *High* or higher security alerts.

### 3.2 `_dependencies.yml` — SCA

- **Dependency Review** (PRs only) compares the dependency graph of base and head. It blocks a PR that adds a dependency with a known vulnerability of **high** or above, or a licence in the deny list (AGPL, SSPL). It comments a summary on failure and shows OpenSSF Scorecard data for new dependencies.
- **OSV-Scanner** inventories every lockfile on every run and uploads SARIF (`sca-osv`) as report-only. The weekly run surfaces advisories published since the last change.

### 3.3 `workflows` — auditing the pipeline itself

zizmor runs twice:
1. A full SARIF report (`workflows-zizmor`) for the Security tab.
2. A gate that fails on **medium or worse**, such as template injection, `pull_request_target` misuse, credential persistence or excessive permissions.

Verified locally: a workflow using `pull_request_target` with `${{ github.event.pull_request.title }}` in `run:` makes the gate exit non-zero.

### 3.4 `_container.yml` — scan what you ship

```text
scan job (PR + main, read-only)            publish job (main only)
───────────────────────────────            ──────────────────────────────────────
build → image.oci.tar (no push)    ─────▶  download the SAME archive
digest = sha256(manifest)                  skopeo copy → ghcr.io/…:sha-<commit>
Syft → sbom.cdx.json                       pushed digest == scanned digest? else FAIL
Trivy image → SARIF (all severities)       cosign sign (keyless, GitHub OIDC)
Trivy config → SARIF                       cosign attest SBOM (CycloneDX)
GATE: fixable HIGH/CRITICAL vulns,         cosign verify + verify-attestation (self-check)
      embedded secrets
GATE: HIGH/CRITICAL misconfiguration
```

- **The bytes don't change between scan and push.** The image is built once into an OCI archive. Every scanner reads that archive, and the publish job pushes the same archive with `--preserve-digests`, then compares digests.
- **Least privilege per job.** The scan job, which runs on PRs, has no `packages` or `id-token` permission. Only the publish job does, and it runs only for pushes to `main`.
- **Keyless signing** creates no key to store or rotate. The signature carries a certificate that states the *workflow identity* (`…/.github/workflows/_container.yml@refs/heads/main`), and the publish job verifies its own signature before finishing.
- **`ignore-unfixed: true`** on the gate: a vulnerability with no fixed version can't be fixed by the team today. It is still in the SARIF report.

Verify an image anywhere:

```bash
cosign verify ghcr.io/OWNER/REPO@sha256:… \
  --certificate-identity-regexp '^https://github\.com/OWNER/REPO/\.github/workflows/_container\.yml@' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

### 3.5 `dast.yml` — ZAP baseline on staging

- Triggered by `deployment_status` for the `staging` environment when it reaches `success`, so it scans what was actually deployed. It can also be run manually with a target URL.
- The target must be an `https://` URL (validated) before ZAP starts.
- The ZAP image is pinned to **2.17.0 by digest**.
- The *baseline* scan is passive plus spidering, with no attack payloads. That makes it safe for a shared staging environment, which a full active scan is not; full scans belong in an ephemeral environment, see [Enterprise](../enterprise/README.md).
- **Gating through [`.zap/rules.tsv`](./.zap/rules.tsv).** Eight high-signal rules are `FAIL`: missing cookie flags, missing clickjacking, `X-Content-Type-Options`, HSTS and CSP headers, and application error disclosure. Noisy rules are `IGNORE`, and everything else is `WARN`.
- **`-I` matters.** The action's source fails the job on ZAP exit code **2 (warnings)** as well as 1 when `fail_action` is true. `-I` makes warnings non-failing, so only `FAIL` rules break the build.
- `allow_issue_writing: false`: findings stay in the run artifact instead of public GitHub issues.

All rule IDs were checked against ZAP's scanner registry, and the comment syntax against ZAP's config parser.

---

## 4. Security of the pipeline itself

| Concern | Control |
|---|---|
| Token scope | `permissions: {}` at the top; each job requests and comments what it needs; zizmor *auditor* persona reports no findings |
| Fork PRs | Scan jobs are read-only plus SARIF upload; publish never runs on PRs |
| Scanner supply chain | Gitleaks and OSV-Scanner verified by SHA-256; Semgrep, zizmor and Trivy pinned by version; actions pinned by SHA; ZAP image by digest |
| Signing identity spoofing | Verification pins issuer *and* workflow path regex, not just "signed by someone" |

---

## 5. Repository contract

| Item | Expectation |
|---|---|
| `Dockerfile` at the root | The hardened example in this folder works for a Node.js service |
| `codeql-languages` | Edit the JSON list in `devsecops.yml` for your languages |
| Staging deployments | Your CD sets a GitHub deployment status with `environment: staging` and an `environment_url` (GitHub environments do this automatically) |
| `.zap/rules.tsv` | Tune per application; keep `FAIL` for rules you will actually fix |

---

## 6. One-time setup

1. Enable **GitHub Code Security** (private repos), Dependabot alerts and security updates.
2. Ruleset on `main`: require `security-gate`; **Require code scanning results** (CodeQL, block on *High* security alerts).
3. Package settings: link the GHCR package to the repository, so the `GITHUB_TOKEN` can push to it.
4. Make sure staging deployments create GitHub deployment statuses (environment `staging`).

---

## 7. Operating it

| Situation | What to do |
|---|---|
| Trivy gate fails on a base-image CVE | Rebuild on the patched base (Dependabot `docker` PR); the weekly run catches new ones |
| A finding is a false positive | Dismiss in the Security tab **with a reason** (SARIF tools), `# nosemgrep: id` (Semgrep), `.trivyignore` with a comment (Trivy) |
| ZAP fails on a header rule | Fix the header (usually one middleware line) or set the rule to `WARN` with a justification in the PR |
| Signature verification fails at deploy time | Treat as an incident: the image wasn't produced by this workflow on `main` |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| OCI archive + artifact hand-off | Build twice, or build-and-push in the scan job | Guarantees scanned = shipped while keeping write permissions out of PR jobs |
| Keyless (Sigstore) | Long-lived cosign key in a secret | Nothing to leak or rotate; identity is the workflow, verifiable by anyone |
| ZAP baseline on staging | Full active scan | Safe on shared environments; active scans move to an ephemeral namespace at Enterprise |
| Single container engine (Trivy) | Trivy + Grype | One engine is enough at this size; Enterprise adds a second for depth |
| zizmor gate at medium | Gate on everything | Low and informational findings are advice; medium and above are exploitable patterns |

---

## 9. When to move to the next tier

- Auditors want **verified-secret** detection, not just pattern matches, so add TruffleHog.
- Production clusters must **refuse unsigned images**, which needs admission policy (Kyverno).
- You need **active DAST** without risking staging, which means ephemeral namespaces.
- Exceptions need **expiry dates** and owners.
- You want a **nightly** re-scan of what is deployed, not just what changed.

All of these are in [Enterprise](../enterprise/README.md).

---

## 10. Validation and known limitations

**Validated:**

- `actionlint` 1.7.12 on an isolated copy. It caught `runner.temp` used in a job-level `env:`, which was fixed by following the reference implementation's `$GITHUB_ENV` approach.
- `shellcheck` 0.11.0.
- `zizmor` 1.33.1 with no findings in either the default or the auditor persona.
- Every `uses:` is SHA-pinned.
- The zizmor SARIF output and gate were run locally, including a negative test.
- The ZAP rule IDs, config syntax and action fail-logic were checked against upstream sources.
- Dependency Review inputs were checked against `action.yml` at the pinned SHA.

**Not executed end to end:** needs GHCR, Sigstore and a staging deployment.

**Limitations:**

- CodeQL `build-mode: none` suits interpreted languages. Compiled languages may need `autobuild` or `manual`.
- The ZAP baseline doesn't authenticate, so pages behind login aren't covered.
- The container stage assumes one image per repository. Monorepos should combine it with the [DevOps Enterprise](../../devops/enterprise/README.md) affected-services matrix.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/devsecops.yml`](./.github/workflows/devsecops.yml) | Orchestrator, zizmor job, gate |
| [`.github/workflows/_code-scan.yml`](./.github/workflows/_code-scan.yml) | Gitleaks, CodeQL, Semgrep |
| [`.github/workflows/_dependencies.yml`](./.github/workflows/_dependencies.yml) | Dependency Review, OSV-Scanner |
| [`.github/workflows/_container.yml`](./.github/workflows/_container.yml) | Build → scan → push → sign → attest → verify |
| [`.github/workflows/dast.yml`](./.github/workflows/dast.yml) | ZAP baseline after staging deployments |
| [`.zap/rules.tsv`](./.zap/rules.tsv) | ZAP FAIL / WARN / IGNORE per rule |
| [`Dockerfile`](./Dockerfile), [`.dockerignore`](./.dockerignore) | Hardened multi-stage image |
| [`.gitleaks.toml`](./.gitleaks.toml), [`.github/dependabot.yml`](./.github/dependabot.yml) | As in Startup, plus Docker base images |
