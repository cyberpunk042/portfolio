# DevSecOps — Enterprise: architecture & operations

**What this is.** A complete security pipeline for a large organisation with compliance obligations. It scans secrets, code, libraries and container images on every change, and publishes only images that passed. It attacks a disposable copy of the running application. And it lets Kubernetes refuse any image that does not carry the pipeline's signature. It is the full answer to the request quoted below.

**The problem it solves.** At this size a single missed finding can become a reportable incident. Auditors want evidence, not promises: which checks ran on the exact image in production, who built it, and which risks were accepted, by whom, until when. One scanner per category misses things another would catch. Passive web checks miss what only an actual attack reveals. And a signature means nothing if the cluster runs unsigned images anyway.

**How it works**, in five steps:

1. **Static checks, on every change.** Two tools per category: Gitleaks and TruffleHog for secrets (TruffleHog also tests whether a found credential still works), CodeQL and Semgrep for code, Dependency Review and OSV-Scanner for libraries. Each blocks only on findings that matter, and reports everything else to GitHub's Security tab.
2. **Build once, scan the file.** The container image is built into a single file. Syft lists its contents, and Trivy and Grype both scan it; a fixable serious vulnerability or a secret inside the image blocks the change.
3. **Publish exactly what was scanned.** For trusted changes only (not from forks or Dependabot), that same file is pushed to the registry. The pushed fingerprint is checked against the scanned one. The image is then signed, with its contents list and scan result attached, without any stored signing key.
4. **Attack a disposable copy.** The published image is deployed into a temporary, locked-down namespace of a dedicated test cluster. ZAP crawls it and runs an active scan for up to 30 minutes; a High-risk finding blocks the change. The namespace is deleted afterwards.
5. **One check, then the cluster checks again.** `security-gate` passes only when every stage passed. In production, Kyverno admits only images signed by this pipeline from `main`, with both attachments present. Accepted risks live in reviewed exception files, each with a ticket reference, and an expiry date where the tool supports one (§8).

**What you need:**

- GitHub Code Security on private repositories;
- a dedicated Kubernetes cluster for the attack tests: Amazon EKS in this example, and §6 shows the changes for Google GKE and Azure AKS;
- Kyverno on your clusters, and the organisation settings in §10;
- a staged rollout plan (§11).

**What you get:**

- two independent scanners wherever a miss is expensive;
- images whose scan, contents list and signature all refer to the same bytes;
- a real attack test on every trusted change;
- clusters that refuse anything that did not come through the pipeline.

> **Catalogue tier:** Enterprise (150+ engineers, compliance obligations). Builds on [Scale-up](../scaleup/README.md) with verified-secret detection, a second engine per scan category, active DAST in an ephemeral namespace, admission enforcement and expiring exceptions. This repository's own CI reuses `_secrets.yml`, `_sast.yml` and `_sca.yml` from this folder unchanged (a unit test fails if the copies drift).

> **Request (verbatim):** "in CI/CD i want a complete corpo pipeline: SAST, DAST, SCA, secrets scanning, and container image scanning"
>
> **Scoped to:** GitHub Actions · open-source scanners · container deployed to Kubernetes for DAST · pipeline YAML + this document.

| Field | Value |
|---|---|
| **Status** | Reference implementation, statically validated (see §12) |
| **Versions current as of** | 2026-12-16 |
| **Entry point** | `.github/workflows/devsecops.yml` |
| **Single required check** | `security-gate` |


### How to read this page

| If you want to… | Read |
|---|---|
| Understand the principles behind every choice | §1 |
| See what runs, on which event | §2 |
| Look up one scanner: what it checks, what blocks | §3, then the summary in §4 |
| Understand how the published image is proven to be the scanned one | §5 |
| Understand the attack test and its isolation | §6 |
| Make the cluster refuse unsigned images | §7 |
| Accept a risk or dismiss a false alarm | §8 |
| Update a scanner or an action | §9 |
| Set it up and roll it out | §10, then §11 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/devsecops/enterprise/TUTORIAL.md) |
| Know what was tested, and what was not | §12 |

### Words used on this page

| Term | What it means here |
|---|---|
| Pull request (PR; plural PRs) | A proposed change to `main`, reviewed and checked before it is merged. |
| CI (continuous integration), CD (continuous delivery) | CI checks every change automatically; CD deploys it. |
| Principles P1 (least privilege) to P8 (untrusted code gets no credentials) | The eight rules in §1 that every other section applies. P2 (immutable dependencies), P3 (scan what you ship), P4 (two engines), P5 (gate on signal), P6 (evidence travels with the image), P7 (one required check). |
| SAST (static application security testing) | Reading source code, without running it, to find dangerous patterns. Here, CodeQL and Semgrep. |
| SCA (software composition analysis) | Checking the libraries you depend on for known vulnerabilities (CVEs, plural of CVE: Common Vulnerabilities and Exposures) and licences. |
| DAST (dynamic application security testing), ZAP (Zed Attack Proxy) | DAST tests the running application from the outside. ZAP is the open-source tool that does it; here it runs an *active* scan, which sends real attack payloads, so it only ever targets a disposable copy. |
| Verified secret | A credential that TruffleHog confirmed still works by asking the service that issued it. Only verified secrets block; unverified candidates are warnings. |
| Code Security, code scanning, SARIF (Static Analysis Results Interchange Format) | GitHub's paid security add-on (free on public repositories). Code scanning collects findings in the Security tab; SARIF is the file format scanners send them in. |
| OCI (Open Container Initiative) archive, digest | An image saved as one file, and its fingerprint (`sha256:…`). The same digest means the same bytes. |
| SBOM (software bill of materials) | The list of every package inside an image, produced by Syft. |
| Keyless signing, cosign, OIDC (OpenID Connect) | cosign signs with a short-lived certificate issued for this workflow's identity, proved with GitHub's OIDC token, so there is no signing key to store. |
| Attestation | A signed statement attached to an image. Here two: its SBOM, and its vulnerability scan result. |
| GHCR (GitHub Container Registry) | GitHub's registry for container images, `ghcr.io`. |
| GHA (GitHub Actions) cache | Build layers stored by GitHub Actions between runs, so rebuilding an unchanged layer is skipped. |
| Ephemeral namespace | A Kubernetes namespace created for one run and deleted after it (a nightly job removes any left behind). |
| Amazon EKS, Google GKE, Azure AKS (each cloud's Kubernetes service) | Managed Kubernetes on AWS, Google Cloud and Azure. EKS is implemented here. |
| IAM (Identity and Access Management) role, RBAC (role-based access control) | The AWS identity the attack-test job assumes, and the Kubernetes permissions it is mapped to: only its own namespaces, never cluster-admin. |
| TLS (Transport Layer Security) | The encryption behind HTTPS; a reason port-forwarding was chosen, since it needs none per run (§6). |
| Kyverno, admission | Kyverno is a policy engine inside Kubernetes. Admission is the moment Kubernetes accepts or refuses a new or changed workload (pod CREATE (new) and UPDATE (changed) requests). |
| CRD (CustomResourceDefinition) | A new kind of Kubernetes object added by a tool, such as Kyverno's policy type. |
| Exception file | A reviewed file listing accepted findings, with a ticket and, where the tool supports it, an expiry date (§8). |
| CODEOWNERS (the code owners file) | A GitHub file naming the team that must approve changes to each path; here the security team owns workflows, exception files and policies. |
| CLI (command-line interface), MIT (a permissive open-source licence), TOML (a configuration file format) | Used in §3 and §12. |
| Pinned to a commit SHA (Secure Hash Algorithm; plural SHAs) | An action identified by the fingerprint of one exact commit instead of a movable version name (§9). |
| Merge queue | A GitHub feature that tests approved pull requests combined with `main` before merging them (`merge_group` event). |
| Severity levels: ERROR (error), CRITICAL (critical), HIGH (high) | Semgrep blocks on ERROR; Trivy and Grype block on fixable CRITICAL and HIGH vulnerabilities. |
| CVE (Common Vulnerabilities and Exposures; plural CVEs), GHSA (GitHub Security Advisory) | Identifiers of published vulnerabilities. |
| Licences: GPL (GNU General Public License), AGPL (Affero GPL), SSPL (Server Side Public License), BUSL (Business Source License) | Licences the dependency review denies by default, because of the obligations they place on your own code. |
| AF (Automation Framework) | ZAP's plan format, [`.zap/af-plan.yaml`](./.zap/af-plan.yaml), describing each step of the scan. |
| OS (operating system) packages | The system libraries inside an image, scanned along with the application's own libraries. |
| AWS (Amazon Web Services) STS (Security Token Service) | Amazon's cloud and its credential service; an example of a provider TruffleHog asks to verify a key. |
| HTML (the web page format) | One of the ZAP report formats. |

---

## Table of contents

1. [Design principles](#1-design-principles)
2. [Pipeline topology](#2-pipeline-topology)
3. [Stage reference](#3-stage-reference)
4. [Gate policy matrix](#4-gate-policy-matrix)
5. [Artifact integrity: scan what you ship](#5-artifact-integrity-scan-what-you-ship)
6. [DAST architecture](#6-dast-architecture)
7. [Admission enforcement](#7-admission-enforcement)
8. [Exceptions & triage](#8-exceptions--triage)
9. [Version inventory & update procedure](#9-version-inventory--update-procedure)
10. [Organisation prerequisites](#10-organisation-prerequisites)
11. [Rollout sequence](#11-rollout-sequence)
12. [Validation performed & known limitations](#12-validation-performed--known-limitations)
13. [Repository layout](#13-repository-layout)

---

## 1. Design principles

| # | Principle | How it is implemented |
|---|---|---|
| P1 | **Least privilege** | `permissions: {}` at every workflow root; each job grants only what it uses. `id-token: write` exists only in `publish` and `dast`. `persist-credentials: false` on every checkout. |
| P2 | **Immutable dependencies** | Every action pinned to a 40-char commit SHA (with `# vX.Y.Z` comment). Every downloaded binary SHA-256 verified against the upstream release checksum file. |
| P3 | **Scan what you ship** | The image is built once into an OCI archive; all scanners read that archive; the same bytes are pushed with `--preserve-digests`; the registry digest is asserted equal to the scanned digest (§5). |
| P4 | **Two engines where misses are expensive** | SAST: CodeQL + Semgrep. Secrets: Gitleaks + TruffleHog. Container: Trivy + Grype. SCA: Dependency Review (PR diff) + OSV-Scanner (full inventory). |
| P5 | **Gate on signal, report everything** | SARIF for every scanner goes to Code Scanning at all severities. Gates fire only on high-confidence, actionable classes (verified secrets, fixable HIGH/CRITICAL, ERROR-level SAST, High DAST alerts). |
| P6 | **Evidence travels with the artifact** | Signature, SBOM attestation and vulnerability-scan attestation are bound to the image digest in the registry, verified at admission (§7). |
| P7 | **One required check** | `security-gate` aggregates all stages, so branch protection never has to track job renames. |
| P8 | **Untrusted code gets no credentials** | Fork PRs and Dependabot PRs run all static gates but never `publish` or `dast`. |

---

## 2. Pipeline topology

```mermaid
flowchart LR
  subgraph S1["Stage 1 — static gates (all events, incl. forks)"]
    direction TB
    SEC["Secrets<br/>Gitleaks · TruffleHog"]
    SAST["SAST<br/>CodeQL matrix · Semgrep"]
    SCA["SCA<br/>Dependency Review · OSV-Scanner"]
    CON["Container<br/>Build → OCI archive<br/>Syft · Trivy · Grype"]
  end
  subgraph S2["Stage 2 — trusted only"]
    PUB["Publish<br/>skopeo push by digest<br/>cosign sign + attest"]
  end
  subgraph S3["Stage 3 — trusted only"]
    DAST["DAST<br/>ephemeral namespace<br/>ZAP Automation Framework"]
  end
  GATE{{"security-gate<br/>(required check)"}}
  SEC & SAST & SCA & CON --> PUB --> DAST
  SEC & SAST & SCA & CON & PUB & DAST --> GATE
  PUB -. "signature + SBOM + vuln attestations" .-> REG[(Registry)]
  REG -. "verified at admission" .-> K8S[[Kyverno ImageValidatingPolicy]]
```

### Triggers

| Event | Stage 1 | Publish | DAST | Notes |
|---|---|---|---|---|
| `pull_request` (same repo) | ✅ | ✅ tag `sha-<merge-sha>` | ✅ | Diff-aware Semgrep, Gitleaks/TruffleHog on PR commits only |
| `pull_request` (fork / Dependabot) | ✅ | ⛔ | ⛔ | Gate accepts `skipped` for publish/DAST only here |
| `merge_group` | ✅ | ✅ | ✅ | Same guarantees as PR at merge-queue head |
| `push` to `main` | ✅ | ✅ + alias tag `main` | ✅ | `main` alias consumed by nightly re-scan |
| `schedule` (`security-nightly.yml`) | full-history secrets, full SCA, re-scan `:main`, DAST janitor | — | — | Catches newly disclosed CVEs in already-shipped images |

Concurrency: superseded PR runs are cancelled; `main` runs are never cancelled.

---

## 3. Stage reference

### 3.1 Secrets — `_secrets.yml`

| Tool | Mode | Scope | Output | Gate |
|---|---|---|---|---|
| **Gitleaks 8.30.1** (binary, checksum-verified) | `gitleaks git --redact --log-opts <range>` with `.gitleaks.toml` (`useDefault = true` + org rules) | PR `base..head` · push `before..after` · merge queue `base..head` · nightly full history | SARIF → Code Scanning `secrets-gitleaks` | **Any finding fails** |
| **TruffleHog 3.100.1** (binary, checksum-verified) | `trufflehog git --results=verified,unknown --json` | same range (`--since-commit` / `--branch`) | `::error` / `::warning` annotations (metadata only — raw secret is never printed) | **Verified (live) credential fails**; unverified → warning |

Why two tools: Gitleaks is fast pattern/entropy detection with SARIF; TruffleHog proves whether a candidate is *live* by calling the provider, which is what decides incident severity.

Why the binary and not `gitleaks/gitleaks-action`: the action requires a paid `GITLEAKS_LICENSE` for organisation-owned repositories; the CLI is MIT-licensed.

Egress note: TruffleHog verification sends candidate credentials to the issuing provider's API (e.g. AWS STS). If policy forbids that, change `--results=verified,unknown` to `--no-verification` and gate on Gitleaks alone.

### 3.2 SAST — `_sast.yml`

| Tool | Config | Scope | Output | Gate |
|---|---|---|---|---|
| **CodeQL** (`codeql-action` v4) | `security-extended` suite, `.github/codeql/codeql-config.yml`, per-language matrix (`build-mode: none / autobuild / manual`) incl. the `actions` language for workflow files | full repo per run | Code Scanning `/language:<lang>` | **Ruleset "Require code scanning results"** (§10) — enforced by GitHub on the PR, not by job exit code |
| **Semgrep 1.189.0** (PyPI, isolated venv) | `p/default`, `p/owasp-top-ten`, plus `.semgrep/` repo rules if present; `--metrics=off` | PR/merge queue: `--baseline-commit <merge-base>` (new findings only); push: full | SARIF `sast-semgrep` + JSON | **Any `ERROR` severity finding fails** |

CodeQL language matrix is a JSON input in `devsecops.yml`. Compiled languages without `build-mode: none` support use `autobuild`, or `manual` with `"build-command"`.

### 3.3 SCA — `_sca.yml`

| Tool | Scope | Output | Gate |
|---|---|---|---|
| **Dependency Review** (`dependency-review-action` v5, `.github/dependency-review-config.yml`) | PR diff of manifests/lockfiles | PR summary comment (on failure), OpenSSF Scorecard warning < 3 | **New runtime dep with vuln ≥ high, or denied licence (AGPL/GPL/SSPL/BUSL), fails** |
| **OSV-Scanner 2.7.1** (binary, checksum-verified) | every lockfile in the tree, recursive | SARIF `sca-osv` | Report-only by default (`fail-on-vulns: true` to enforce) |

Rationale for report-only full inventory: a CVE disclosed today against an unchanged dependency must not block an unrelated PR; it is surfaced in Code Scanning and handled through triage SLAs (§8). New risk is blocked at the PR diff.

Image-level SCA (OS packages and language packages *as installed in the image*) is part of §3.4.

### 3.4 Container image scanning — `_container-build-scan.yml`

| Step | Tool | Detail |
|---|---|---|
| Build | `docker/build-push-action` v7 | `push: false`, `provenance: false`, `sbom: false`, `outputs: type=oci,dest=image.oci.tar`, GHA layer cache, single platform |
| Digest | `skopeo inspect --raw` | sha256 of the manifest inside the archive → job output |
| SBOM | Syft (`anchore/sbom-action`) | CycloneDX JSON from `oci-archive:` |
| Report | Trivy 0.77.0 (`trivy-action` v0.36.0) | `--scanners vuln,secret`, all severities → SARIF `container-trivy` |
| Predicate | Trivy | `--format cosign-vuln` → `trivy-vuln.json` (signed later) |
| **Gate 1** | Trivy | `--severity CRITICAL,HIGH --ignore-unfixed --exit-code 1`, vulns **and embedded secrets** |
| **Gate 2** | Grype (`anchore/scan-action`) over the SBOM | `severity-cutoff: high`, `only-fixed: true`, SARIF `container-grype` |
| Hand-off | `upload-artifact` | archive + SBOM + predicate, 1-day retention, only if both gates pass |

Both gates run even if the first fails (`!cancelled()`), so one run shows every blocking finding.

### 3.5 Publish — `_container-publish.yml`

1. `skopeo copy --all --preserve-digests oci-archive:… docker://<repo>:sha-<sha>`
2. **Abort if pushed digest ≠ scanned digest.**
3. Optional alias tag (`main`) copied by digest.
4. `cosign sign --yes <repo>@<digest>` — keyless; certificate identity = this reusable workflow file.
5. `cosign attest --type cyclonedx` (SBOM) and `--type vuln` (Trivy result).
6. `cosign verify` + `cosign verify-attestation` against the expected identity regex before the job succeeds.

### 3.6 DAST — `_dast.yml`

See §6.

### 3.7 Aggregation — `security-gate`

Reads `toJSON(needs)`. Every stage must be `success`; `publish`/`dast` may be `skipped` **only** for untrusted events (fork or Dependabot PR). Anything else — including `cancelled` — fails.

---

## 4. Gate policy matrix

| Category | Blocks merge when… | Reported but not blocking | Where findings live |
|---|---|---|---|
| Secrets (repo) | Gitleaks finding in the scanned range · TruffleHog **verified** credential | Unverified TruffleHog candidates | Code Scanning `secrets-gitleaks`, job annotations |
| Secrets (image) | Trivy secret finding ≥ HIGH inside the image | lower-severity secret findings | `container-trivy` |
| SAST | CodeQL alert at/above ruleset threshold · Semgrep `ERROR` introduced by the change | Semgrep `WARNING`/`INFO`, CodeQL below threshold | `/language:*`, `sast-semgrep` |
| SCA | New dependency with advisory ≥ high · denied licence | Existing inventory vulns (OSV) | PR comment, `sca-osv` |
| Container | Fixable HIGH/CRITICAL (Trivy **or** Grype) | Unfixed and lower severities | `container-trivy`, `container-grype` |
| DAST | Any **High** risk alert (AF `exitStatus` exit 1) or plan error | **Medium** → exit 2 → warning | `zap-report-*` artifact (HTML/JSON/SARIF) |
| Integrity | Digest mismatch · signature/attestation self-verify failure | — | publish job log |

Thresholds are inputs (`gate-severity`, Semgrep severity filter in the gate step, `exitStatus` levels in `.zap/af-plan.yaml`, `fail-on-severity` in dependency-review config) — change them in one place each.

---

## 5. Artifact integrity: scan what you ship

```mermaid
sequenceDiagram
  participant B as buildx
  participant D as OCI archive (runner disk)
  participant S as Syft / Trivy / Grype
  participant P as publish job
  participant R as Registry
  B->>D: type=oci (single manifest)
  D->>S: scanned in place (no registry round-trip)
  Note over D: digest D1 = sha256(manifest)
  D->>P: artifact hand-off (same bytes)
  P->>R: skopeo copy --preserve-digests
  R-->>P: digest D2
  P->>P: assert D1 == D2 else fail
  P->>R: cosign sign / attest @D2
```

Controls that make the chain trustworthy:

| Control | Threat addressed |
|---|---|
| Actions pinned by commit SHA | Tag hijacking. In March 2026 attackers force-pushed 76 of 77 `aquasecurity/trivy-action` tags and all `setup-trivy` tags to credential-stealing commits (GHSA-69fq-xp46-6x23 / CVE-2026-33634). The pin here is `v0.36.0` @ `ed142fd…`, a post-incident release whose own `setup-trivy` reference is SHA-pinned. |
| Binary checksums | Release-asset substitution |
| Digest assertion | "Scanned image A, deployed image B" |
| Keyless signature bound to workflow path | A stolen registry token cannot produce an admissible image |
| Org policy "Require actions to be pinned to a full-length commit SHA" | Regression to tag pins in any repo (§10) |

---

## 6. DAST architecture

```mermaid
flowchart LR
  subgraph Runner["GitHub-hosted runner"]
    ZAP["ZAP container<br/>--network host"]
    PF["kubectl port-forward<br/>127.0.0.1:18080"]
    ZAP -->|HTTP| PF
  end
  subgraph Cluster["DAST cluster (EKS reference)"]
    subgraph NS["namespace dast-RUN-ATTEMPT<br/>PSS restricted · ResourceQuota · default-deny NetworkPolicy"]
      SVC[Service] --> POD["App pod<br/>image@sha256:…"]
    end
  end
  PF -->|kubelet stream| SVC
  GH[(GitHub OIDC)] -->|AssumeRoleWithWebIdentity| IAM[IAM role] -->|EKS access entry| Cluster
```

**Sequence:**

1. OIDC sign-in, then kubeconfig.
2. Namespace, with its quota and NetworkPolicy.
3. `helm upgrade --install` with `image.repository` and `image.digest`.
4. Port-forward, and a readiness loop on `health-path`.
5. The ZAP AF plan, then its reports.
6. Teardown, which always runs (`always()`).

A nightly janitor deletes `managed-by=devsecops-dast` namespaces older than 6 h.

**Why port-forward rather than Ingress:** no DNS/TLS/ingress-class dependency per run, and the target is never exposed beyond the runner. Port-forward traffic is not subject to NetworkPolicy, so the namespace can deny all egress outside itself while ZAP still reaches the app — the system under attack cannot pivot.

**ZAP plan (`.zap/af-plan.yaml`):** `passiveScan-config` → (optional `openapi`) → `spider` → `passiveScan-wait` → `activeScan` (30 min cap) → HTML/JSON/SARIF reports → `exitStatus` (`errorLevel: High`, `warnLevel: Medium`). For APIs, enable the `openapi` job — coverage is far higher than spidering.

**Authenticated scanning:** set repository/org secret `DAST_AUTH_HEADER_VALUE` (e.g. `Bearer <token for a dedicated test principal>`). It is passed as `ZAP_AUTH_HEADER_VALUE`, scoped with `ZAP_AUTH_HEADER_SITE=127.0.0.1`. Use a short-lived token minted for the DAST tenant only.

**Chart contract:** the chart must render the image as `{{ .Values.image.repository }}@{{ .Values.image.digest }}`, comply with Pod Security `restricted`, fit the quota (4 CPU / 8 Gi requests), and run its dependencies inside the namespace. `deploy/helm/values-dast.yaml` is the overlay.

**Other clouds** — replace the two credential steps only:

| Cloud | Credential step | Kubeconfig |
|---|---|---|
| EKS (implemented) | `aws-actions/configure-aws-credentials` (OIDC role) | `aws eks update-kubeconfig` |
| GKE | `google-github-actions/auth` (Workload Identity Federation) | `google-github-actions/get-gke-credentials` |
| AKS | `azure/login` (federated credential) | `azure/aks-set-context` |

Pin each replacement action by SHA, same as the rest.

---

## 7. Admission enforcement

`policy/kyverno/verify-images.yaml` — Kyverno `ImageValidatingPolicy` (`policies.kyverno.io/v1`):

| Check | Requirement |
|---|---|
| Signature | Keyless, issuer `https://token.actions.githubusercontent.com`, subject regex `^https://github.com/<org>/<repo>/.github/workflows/_container-publish.yml@refs/heads/main$` |
| SBOM attestation | in-toto type `https://cyclonedx.org/bom`, same identity |
| Vuln attestation | in-toto type `https://cosign.sigstore.dev/attestation/vuln/v1`, same identity |
| Digest | `mutateDigest: true`, `verifyDigest: true` — tags are resolved and locked to digests |
| Action | `Deny` on Pod CREATE/UPDATE |

Production clusters admit only images built from `main`. The DAST cluster needs either a separate policy accepting `refs/pull/*` and `gh-readonly-queue/*` refs, or `validationActions: [Audit]`.

Cosign v3 writes signatures as Sigstore bundles by default; use a Kyverno release with Cosign v3 support (1.17+).

---

## 8. Exceptions & triage

| Scanner | Exception file | Expiry | Required metadata |
|---|---|---|---|
| Gitleaks | `.gitleaksignore` (fingerprints), `[[allowlists]]` in `.gitleaks.toml` | — | ticket reference in comment |
| Trivy | `.trivyignore.yaml` | `expired_at` (native) | `statement` with ticket |
| Grype | `.grype.yaml` | none native — review in triage | comment with ticket + date |
| OSV-Scanner | `osv-scanner.toml` | `ignoreUntil` (native) | `reason` |
| Dependency Review | `allow-ghsas` in config | none native | comment with ticket + date |
| ZAP | `alertFilter` job in AF plan | none native | comment with ticket |
| CodeQL / Semgrep | dismiss in Code Scanning UI with reason; `nosemgrep: <rule-id>` inline | — | dismissal comment |

Protect these files with `CODEOWNERS` → AppSec team, so every exception is a reviewed change.

Suggested remediation SLAs to configure in your vulnerability-management process: Critical 7 days · High 30 days · Medium 90 days · verified secret: revoke immediately, then rewrite history if required.

---

## 9. Version inventory & update procedure

### Actions (Dependabot-managed, `.github/dependabot.yml`, weekly, 7-day cooldown)

| Action | Version | Commit SHA |
|---|---|---|
| actions/checkout | v7.0.1 | `3d3c42e5aac5ba805825da76410c181273ba90b1` |
| actions/upload-artifact | v7.0.2 | `cf430e030ddbb5b0abf93d22962f4752f3646cd9` |
| actions/download-artifact | v8.0.2 | `9000827ccba6bdab643e8b6fd33ac0654aef8333` |
| actions/dependency-review-action | v5.0.1 | `bbc44d14a204704ccc493733616cd1e93a0321ec` |
| github/codeql-action (init/analyze/upload-sarif) | v4.39.7 | `536ab0cf61cdc964bbc218ac93b5274e7c297b2c` |
| docker/setup-buildx-action | v4.4.1 | `f87e5991a6d7451dcb8d9637bfbc97413f497069` |
| docker/build-push-action | v7.4.0 | `c3c9e263c25d99ce0380d002d59b67737d91b0dc` |
| docker/metadata-action | v6.2.0 | `dc802804100637a589fabce1cb79ff13a1411302` |
| docker/login-action | v4.8.0 | `8aa5831fb8d48d8f76594c7ddde61ae58019f550` |
| aquasecurity/trivy-action | v0.36.0 | `ed142fd0673e97e23eac54620cfb913e5ce36c25` |
| anchore/sbom-action | v0.24.4 | `dfcb83b97731532d72be422cbc51ee64adb6fd56` |
| anchore/scan-action | v7.4.3 | `11983a512817154c80a9db660c1a184be7513ed6` |
| sigstore/cosign-installer | v4.1.4 | `881c63bd87e38389154debd8331404ce7ca8a3ab` |
| aws-actions/configure-aws-credentials | v6.3.3 | `789683517d297d8e6dae7a179e3ab5483a61a739` |

All SHAs were resolved from `git ls-remote --tags` (peeled) on 2026-12-16.

### Tools (manual bump — Dependabot does not track these)

| Tool | Version | Integrity | Where |
|---|---|---|---|
| Gitleaks | 8.30.1 | sha256 `551f6fc8…f2470eb` | `_secrets.yml` inputs |
| TruffleHog | 3.100.1 | sha256 `b2460688…60ad69` | `_secrets.yml` inputs |
| OSV-Scanner | 2.7.1 | sha256 `fb7dab19…2f6ee8` | `_sca.yml` inputs |
| Semgrep | 1.189.0 | PyPI version pin | `_sast.yml` input |
| Trivy | v0.77.0 | installed by pinned `setup-trivy` | `trivy-version` input |
| Cosign | v3.1.6 | verified by `cosign-installer` | `cosign-release` input |
| ZAP | 2.17.0 | image digest `sha256:9624669d…9f328af` | `zap-image` input |

Bump procedure for checksum-pinned binaries:

```bash
V=8.31.0   # example
curl -sSfL "https://github.com/gitleaks/gitleaks/releases/download/v${V}/gitleaks_${V}_checksums.txt" \
  | grep linux_x64.tar.gz
# update gitleaks-version + gitleaks-sha256 defaults in the same PR
```

Never bump a scanner during an active supply-chain advisory for that scanner; check its GitHub Security Advisories first.

---

## 10. Organisation prerequisites

| # | Setting | Value |
|---|---|---|
| 1 | GitHub Code Security / Advanced Security | Required on **private/internal** repos for CodeQL, SARIF upload to Code Scanning, and Dependency Review. Public repos: free. |
| 2 | Dependency graph | Enabled (Dependency Review depends on it) |
| 3 | Actions policy (org) | "Require actions to be pinned to a full-length commit SHA" ✔; allow-list the owners used above |
| 4 | Ruleset on `main` | Require status check **`security-gate`**; require merge queue (optional); require PR review |
| 5 | Ruleset on `main` — code scanning | "Require code scanning results": CodeQL, security alerts **High or higher**, alerts **Errors** |
| 6 | Workflow permissions (org) | Default `GITHUB_TOKEN` read-only; fork-PR workflows require approval |
| 7 | Environment `dast` | Variables `AWS_REGION`, `DAST_AWS_ROLE_ARN`, `DAST_EKS_CLUSTER`; deployment branch rule: `main`, `gh-readonly-queue/*`, and PR merge refs as your policy allows |
| 8 | Secret (optional) | `DAST_AUTH_HEADER_VALUE` |
| 9 | GHCR | Package visibility private; the repository has write access to its package; the DAST and prod clusters have pull credentials |
| 10 | CODEOWNERS | `.github/workflows/`, exception files (§8), `.zap/`, `policy/` → AppSec + Platform |
| 11 | Centralisation (multi-repo) | Move the `_*.yml` reusable workflows to a central repo and call them as `org/security-workflows/.github/workflows/_sast.yml@<sha>`; enforce with an org-level required-workflow ruleset. Update the Kyverno identity regex to that repo path. |

### AWS IAM trust policy for the DAST role

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
        "token.actions.githubusercontent.com:sub": "repo:<ORG>/<REPO>:environment:dast"
      }
    }
  }]
}
```

The role needs `eks:DescribeCluster` plus an **EKS access entry** mapped to a Kubernetes RBAC role allowing: create/delete `namespaces` labelled `app.kubernetes.io/managed-by=devsecops-dast`; full control inside them (Helm release objects, `pods/portforward`, `resourcequotas`, `networkpolicies`). Do not grant cluster-admin. Use a dedicated DAST cluster or node pool — never production.

---

## 11. Rollout sequence

| Phase | Duration | Mode | Exit criterion |
|---|---|---|---|
| 0 — Baseline | 1–2 wk | All jobs run; `security-gate` not yet required; Kyverno `Audit` | Backlog triaged; exception files populated with tickets + expiry |
| 1 — Block new risk | 2–4 wk | Require `security-gate`; code-scanning ruleset on | False-positive rate acceptable to engineering |
| 2 — Enforce runtime | — | Kyverno `Deny` in prod; `fail-on-vulns: true` on OSV if desired | Zero unsigned workloads in prod |
| 3 — Centralise | — | Reusable workflows in central repo + required-workflow ruleset | All repos on the shared pipeline |

---

## 12. Validation performed & known limitations

### Validated in this build

| Check | Result |
|---|---|
| `actionlint` 1.7.12 + `shellcheck` over all workflows | clean |
| YAML/TOML parse of every config | clean |
| All `uses:` SHA-pinned, SHAs resolved from upstream tags | 14 actions, 0 tag pins |
| Release checksums for Gitleaks / TruffleHog / OSV-Scanner | downloaded and `sha256sum -c` OK |
| Gitleaks step against a test repo with a planted key | exit 1, SARIF with 2 results |
| TruffleHog step + gate | unverified → warning, exit 0; simulated verified → exit 1; raw secret never printed |
| Semgrep scan + ERROR gate (local rule) | finding annotated, exit 1 |
| OSV-Scanner on a tree with no lockfiles | exit 0 with `--allow-no-lockfiles` |
| `security-gate` logic (5 scenarios incl. fork-skip and trusted-skip) | correct pass/fail in all |
| CLI flags of every scanner | checked against `--help` of the pinned versions |

### Not validated here — verify on first run

| Item | Why | Action |
|---|---|---|
| End-to-end run on GitHub-hosted runners | no runner/cluster available in this environment | run on a sandbox repo first |
| `skopeo` digest equality, cosign sign/attest/verify | needs registry + OIDC | the publish job asserts it and fails loudly if wrong |
| Kyverno policy schema | needs a cluster with the CRD | `kubectl apply --dry-run=server -f policy/kyverno/` |
| ZAP AF plan semantics & exit codes | needs Docker + target | run once with `workflow_dispatch`; confirm exit 2 on Medium-only |

### Known limitations (deliberate, documented)

1. **Semgrep is version-pinned, not hash-pinned.** PyPI release files are immutable, but transitive deps resolve at install time. For hash-locking, commit a `requirements.txt` generated with `pip-compile --generate-hashes` and install with `--require-hashes`.
2. **Single-platform image.** Multi-arch requires scanning each platform manifest; extend the matrix per platform and sign the index.
3. **ZAP SARIF is not uploaded to Code Scanning** — its locations are URLs, not repository files. It is kept as an artifact with HTML/JSON.
4. **Port-forward throughput** limits very large active scans; for those, run ZAP in-cluster (Job in the same namespace) and collect reports from a volume.
6. **CodeQL gating depends on the ruleset**, not job exit code — without §10 item 5, CodeQL is advisory.
7. **Grype and Dependency Review have no native exception expiry** — enforce via review/triage.

---

## 13. Repository layout

```
.github/
  workflows/
    devsecops.yml                 # orchestrator (PR / push / merge queue)
    _secrets.yml                  # Gitleaks + TruffleHog
    _sast.yml                     # CodeQL matrix + Semgrep
    _sca.yml                      # Dependency Review + OSV-Scanner
    _container-build-scan.yml     # build OCI archive, Syft, Trivy, Grype
    _container-publish.yml        # push by digest, cosign sign/attest/verify
    _dast.yml                     # ephemeral namespace + ZAP AF
    security-nightly.yml          # full-history secrets, SCA, image re-scan, janitor
  codeql/codeql-config.yml
  dependency-review-config.yml
  dependabot.yml
.gitleaks.toml
.trivyignore.yaml
.grype.yaml
osv-scanner.toml
.zap/af-plan.yaml
deploy/helm/values-dast.yaml      # overlay; your chart lives at deploy/helm/app
policy/kyverno/verify-images.yaml
README.md                         # this document
```

### References

- Trivy supply-chain advisory — https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23
- CodeQL Action v3 deprecation / v4 — https://github.blog/changelog/2025-10-28-upcoming-deprecation-of-codeql-action-v3/
- Actions SHA-pinning enforcement — https://github.blog/changelog/2025-08-15-github-actions-policy-now-supports-blocking-and-sha-pinning-actions/
- Secure use of Actions — https://docs.github.com/en/actions/reference/security/secure-use
- Gitleaks Action licensing — https://github.com/marketplace/actions/gitleaks
- Dependency Review configuration — https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/manage-your-dependency-security/configure-dependency-review-action
- Semgrep CI — https://semgrep.dev/docs/semgrep-ci/sample-ci-configs
- OSV-Scanner — https://google.github.io/osv-scanner/github-action
- ZAP Automation Framework — https://www.zaproxy.org/docs/automate/automation-framework/
- Kyverno ImageValidatingPolicy — https://kyverno.io/docs/policy-types/image-validating-policy/
