# Portfolio — DevSecOps · Platform · Full-Stack

> **Requests (verbatim):**
>
> 1. "I would like to start a DevSecOps, Fullstack, Platform portfolio. I will need to be SPA and we can host it as Github Pages"
> 2. "Its good and all but what I want even more than the current porfolio is to add the examples pipelines for DevOps, DevSecOps, MLOps, for various company size with a proper preview and readme section with explanation of everything. we will do it for CI/CD/Pipelines and later we will do it for IaC, e.g. Terraform."

Personal portfolio of **Jean Fortin-Moreau**, built as a **prerendered single-page application** and hosted on **GitHub Pages**. Its delivery pipeline uses the same security discipline it describes: the secrets, SAST and SCA stages are the reusable workflows from the [DevSecOps — Enterprise example](catalog/pipelines/devsecops/enterprise/README.md), used unchanged.

The site's centrepiece is a **[pipeline catalogue](#6-pipeline-catalogue)**: twelve complete CI/CD examples (DevOps, DevSecOps, MLOps, LLMOps × Startup, Scale-up, Enterprise). Each has real, linted workflow files, an interactive job graph, highlighted source and a long-form README that explains every job, control and trade-off. Alongside it, an **[infrastructure catalogue](#7-infrastructure-catalogue)** publishes the Terraform behind those pipelines: twelve stacks, statically validated in CI (fmt, validate, terraform test, TFLint, Trivy, Checkov). Two pairs have also been run for real on Google Cloud: DevOps · Startup ([evidence](https://github.com/cyberpunk042/devops-startup-demo)) and MLOps · Startup ([evidence](https://github.com/cyberpunk042/mlops-startup-demo)).

|                            |                                                                                                      |
| -------------------------- | ---------------------------------------------------------------------------------------------------- |
| **Live URL**               | `https://cyberpunk042.github.io/portfolio/`                                                          |
| **Stack**                  | React 19 · React Router 8 (framework mode, `ssr:false` + prerender) · Vite 8 · TypeScript 6 (strict) |
| **Locales**                | English (`/`) · French (`/fr`), typed for parity                                                     |
| **Hosting**                | GitHub Pages, deployed by GitHub Actions (no `gh-pages` branch)                                      |
| **Required check**         | `security-gate`                                                                                      |
| **Versions current as of** | 2026-12-16                                                                                           |

![Home page, dark theme](docs/screenshots/01-home-dark.png)

---

## Table of contents

1. [Architecture](#1-architecture)
2. [Architecture decisions](#2-architecture-decisions)
3. [Repository layout](#3-repository-layout)
4. [Local development](#4-local-development)
5. [Content model & editing](#5-content-model--editing)
6. [Pipeline catalogue](#6-pipeline-catalogue)
7. [Infrastructure catalogue](#7-infrastructure-catalogue)
8. [CI/CD and security pipeline](#8-cicd-and-security-pipeline)
9. [Security controls of the site itself](#9-security-controls-of-the-site-itself)
10. [One-time GitHub setup](#10-one-time-github-setup)
11. [Validation performed & known limitations](#11-validation-performed--known-limitations)
12. [Roadmap](#12-roadmap)

---

## 1. Architecture

```mermaid
flowchart LR
  subgraph Build["npm run build (Node, build time)"]
    C["app/content/*.server.ts<br/>typed EN/FR content"] --> L["route loaders"]
    K["catalog/pipelines/**<br/>catalog.yaml · README · workflows"] --> L
    L --> P["prerender: 120 routes, HTML + .data each<br/>+ 1,062 code fragments, one per catalogue file"]
    P --> F["buildEnd<br/>1. SPA fallback → 404.html<br/>2. flatten basename dir<br/>3. hashed CSP per page"]
  end
  F --> V["verify-build<br/>coverage · CSP · ids · fragments · budget · leaks · base path"]
  V --> A[("Pages artifact<br/>build/client")]
  A --> GHP["GitHub Pages<br/>/portfolio/"]
  GHP -->|"deep link: real HTML, 200"| B["Browser"]
  B -->|"hydrate → SPA; client nav fetches *.data; opening a file fetches its fragment"| B
  GHP -->|"unknown URL: 404.html, 404"| B
```

**Request behaviour on GitHub Pages**

| Request                                     | Served file                                 | Status | Result                                 |
| ------------------------------------------- | ------------------------------------------- | ------ | -------------------------------------- |
| `/portfolio/`                               | `index.html` (prerendered)                  | 200    | Full HTML, hydrates                    |
| `/portfolio/fr/projects/devsecops-pipeline` | `fr/projects/devsecops-pipeline/index.html` | 200    | Full HTML, hydrates                    |
| Client-side navigation                      | `<route>.data`                              | 200    | No full page reload                    |
| `/portfolio/anything-else`                  | `404.html` (SPA fallback)                   | 404    | App boots, renders localized 404 route |

---

## 2. Architecture decisions

| #   | Decision                                                        | Alternatives considered                              | Why                                                                                                                                                                                                                                                                        |
| --- | --------------------------------------------------------------- | ---------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| D1  | **Prerender every route** (`ssr:false` + `prerender`)           | Classic SPA + `404.html` redirect hack; `HashRouter` | The redirect hack serves every deep link with HTTP **404**, which crawlers treat as errors. Hash URLs are not indexable as distinct pages. Prerendering gives real HTML with **200** and still hydrates into a SPA. This is React Router's documented static-hosting mode. |
| D2  | **React Router 8 framework mode**                               | Next.js static export, Astro, plain Vite SPA         | Native prerender + SPA fallback, typed route modules (`+types`), loaders that run at build time only, and the same code can move to SSR later without UI changes.                                                                                                          |
| D3  | **Content as typed data in `.server.ts` modules**               | Markdown/MDX, headless CMS, JSON                     | `SiteContent` is one interface implemented by both locales: a missing translation **fails the build**. `.server` modules are guaranteed never to reach the client bundle; each page ships only its own loader data. Verified: no case-study prose appears in any JS chunk. |
| D4  | **Locale in the URL** (`/fr/...`)                               | `localStorage` / `navigator.language` toggle         | Prerendered HTML and hydrated client always agree (no hydration mismatch), each language is indexable, and `hreflang` alternates are correct.                                                                                                                              |
| D5  | **Hash-based CSP via `<meta>`**                                 | No CSP; `'unsafe-inline'`                            | Pages cannot set headers. Hashing each page's inline scripts keeps `script-src` strict. A verifier fails CI on any drift.                                                                                                                                                  |
| D6  | **No UI kit, CSS framework, web fonts or third-party requests** | Tailwind, component libraries, Google Fonts          | Smaller dependency and advisory surface, strict CSP (`default-src 'none'`), no third-party tracking, fast pages.                                                                                                                                                           |
| D7  | **Phone number not published**                                  | Publish full CV contact block                        | A public static site is indexed and scraped. Email and GitHub are published; phone is "on request". Enforced by a unit test.                                                                                                                                               |
| D8  | **Base path from Pages settings at deploy time**                | Hard-coded `/portfolio/`                             | `actions/configure-pages` outputs the real base path and origin, so a custom domain or a user site needs no code change. Default for local builds: `/portfolio/`.                                                                                                          |

---

## 3. Repository layout

```
app/
  root.tsx                    # document shell (locale-neutral), chrome, error boundary
  routes.ts                   # route tree: same modules mounted per locale
  routes.manifest.ts          # single source of truth: pages, slugs, locale paths, prerender list
  routes/                     # home, projects, project/:slug, pipelines (catalogue), experience, skills, contact, not-found
  components/                 # SiteHeader, SiteFooter, ProjectCard, Blocks, PipelineDiagram, PipelineGraph, PipelineCard, Tags
  catalog/                    # build-time catalogue loader: schema (zod), job graph, README rendering, pin check
  content/
    types.ts                  # SiteContent interface (the contract)
    en.server.ts, fr.server.ts# content (build-time only)
    index.server.ts           # locale/SEO resolution for loaders
    identity.ts               # small client-safe identity (name, email, links)
  i18n/                       # UI strings (client), deterministic date formatting, useLocale
  lib/seo.ts                  # title, description, canonical, hreflang, Open Graph
  styles/app.css              # design tokens, dark/light via prefers-color-scheme
scripts/
  csp.ts                      # inline-script hashing + CSP injection
  pages-layout.ts             # 404.html fallback + basename flattening for Pages
  verify-build.ts             # post-build gate (see §9)
  preview.ts                  # local server that behaves like GitHub Pages
tests/                        # Vitest: routes, content parity, CSP, formatting, catalogue
catalog/
  tiers.yaml                  # Startup / Scale-up / Enterprise definitions
  pipelines/<discipline>/     # devops, devsecops, mlops: discipline.yaml (controls)
    <tier>/                   # startup, scaleup, enterprise: catalog.yaml, README.md, real files
  infrastructure/<discipline>/  # same 3 disciplines: discipline.yaml (IaC controls)
    <tier>/                   # catalog.yaml, README.md, .github/workflows/terraform.yml, infra/ (Terraform roots + modules)
scripts/lint-catalog.sh       # actionlint · ShellCheck · zizmor per example, in an isolated git repo
scripts/lint-iac.sh           # terraform fmt · validate · test · TFLint · Trivy · Checkov · conftest per example
scripts/lint-iac-vars/        # per example: the TF_VAR_* its workflow sets, with representative values, for Trivy
scripts/install-lint-tools.sh # pinned, checksum-verified linters for CI
scripts/install-iac-tools.sh  # pinned, checksum-verified Terraform/TFLint/Trivy/conftest for CI
.github/
  workflows/ci.yml            # quality + security stages → security-gate → Pages deploy
  workflows/security-nightly.yml
  workflows/_secrets.yml, _sast.yml, _sca.yml   # reusable, identical to the DevSecOps Enterprise example (tested)
  dependabot.yml, codeql/codeql-config.yml, dependency-review-config.yml, CODEOWNERS
site.config.ts                # BASE_PATH / SITE_ORIGIN (env-overridable)
react-router.config.ts        # ssr:false, prerender, basename, buildEnd hooks
```

---

## 4. Local development

Requirements: Node.js **≥ 22.18** (CI uses the version in `.nvmrc`, 24). Scripts written in TypeScript run directly on Node's built-in type stripping, with no extra runtime dependency.

```bash
npm ci
```

```bash
npm run dev
```

```bash
npm run verify
```

`verify` runs exactly what CI's quality job runs: format check → typecheck (with route typegen) → lint → unit tests → production build → build verification.

To preview the production build **as GitHub Pages serves it** (base path, `index.html` resolution, `404.html` with status 404):

```bash
npm run build && npm run preview
```

| Variable                | Default                          | Purpose                                                        |
| ----------------------- | -------------------------------- | -------------------------------------------------------------- |
| `PORTFOLIO_BASE_PATH`   | `/portfolio/`                    | URL prefix; `/` for a custom domain or `<user>.github.io` repo |
| `PORTFOLIO_SITE_ORIGIN` | `https://cyberpunk042.github.io` | Used for canonical and `hreflang` URLs                         |

---

## 5. Content model & editing

All text lives in `app/content/en.server.ts` and `app/content/fr.server.ts`, both typed as `SiteContent`.

| To…                  | Do this                                                                                                                                          |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| Edit text            | Change both locale files; `tests/content.test.ts` fails if their structure diverges                                                              |
| Add a project        | Add the slug to `PROJECT_SLUGS` in `app/routes.manifest.ts`, then the project to **both** locales (same order). It is prerendered automatically. |
| Write a project page | Compose `body` from typed blocks: `heading`, `paragraph`, `list`, `definitions`, `table`, `callout`, `pipeline-diagram`                          |
| Add a page           | Add it to `PAGES` in the manifest and a route in `app/routes.ts`                                                                                 |

Content sources: the CV (professional experience, skills, projects, stated verbatim or condensed) and the pipeline's own architecture document. The two FactualReport projects are described from their own repositories, limits included. Employer work is described only at the level stated on the CV; no metrics were invented.

---

## 6. Pipeline catalogue

`/pipelines` (and `/fr/pipelines`) publishes **9 example pipelines**. Each is a directory of real files that could be copied into a repository and run:

|               | Startup (1–15 engineers)                                                                         | Scale-up (15–150)                                                                                                    | Enterprise (150+)                                                                                                |
| ------------- | ------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- |
| **DevOps**    | [One workflow from pull request to production](catalog/pipelines/devops/startup/README.md)       | [Build once, promote through staging to an approved production](catalog/pipelines/devops/scaleup/README.md)          | [Monorepo delivery with a merge queue, GitOps and change control](catalog/pipelines/devops/enterprise/README.md) |
| **DevSecOps** | [Free security gates that work on any repository](catalog/pipelines/devsecops/startup/README.md) | [Two SAST engines, scanned-equals-shipped images and DAST on staging](catalog/pipelines/devsecops/scaleup/README.md) | [Corporate DevSecOps pipeline with admission control](catalog/pipelines/devsecops/enterprise/README.md)          |
| **MLOps**     | [Train, gate and serve a model from one workflow](catalog/pipelines/mlops/startup/README.md)     | [Versioned data, a model registry and champion / challenger releases](catalog/pipelines/mlops/scaleup/README.md)     | [Signed, fair and reviewed models, released as GitOps canaries](catalog/pipelines/mlops/enterprise/README.md)    |

**How a page is built** (at build time; the only request a page makes at runtime is a file's code, from this site, when the reader opens that file):

| Source                                                                                                                            | Becomes                                                                                                                                                                   |
| --------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `catalog.yaml` (zod-validated: id, titles EN/FR, why (≤ 35 words EN / 45 FR), summary (≤ 70 / 90), entry points, stack, controls) | Card, header, control checklist compared with the discipline's full list                                                                                                  |
| `jobs` / `needs` of the entry-point workflows                                                                                     | An SVG job graph (levels, reusable-workflow calls, environments), cycles and unknown `needs` fail the build                                                               |
| Every file in the directory                                                                                                       | Syntax-highlighted source (starry-night), one static fragment per file, loaded when the reader opens it; links to GitHub ([design](docs/catalog/file-delivery-design.md)) |
| `README.md`                                                                                                                       | Rendered Markdown (raw HTML disabled, relative links rewritten to GitHub, heading anchors and table of contents)                                                          |
| Any `uses:` not pinned to a full commit SHA                                                                                       | **Build failure**                                                                                                                                                         |

**How the examples are checked** (in CI, `catalog` and `catalog-ml` jobs, §8):

- `scripts/lint-catalog.sh` copies each example into its own temporary git repository and runs `actionlint`, `ShellCheck` and `zizmor`. The copy matters: actionlint resolves local reusable workflows from the repository root, and silently skips them on nested paths.
- The three MLOps examples run `ruff` and their **pytest** suites (11, 15 and 30 tests). The Scale-up and Enterprise suites start a real MLflow tracking server.
- Each README ends with **Validation and known limitations**. It states what was executed locally (scripts, Helm/kustomize renders, `kubeconform`, Docker builds, trained models), what could not be (cloud deployments, keyless signing), and the defects found while building.

The examples are English-only; the French site says so on each page. The **infrastructure catalogue (§7)** publishes the Terraform behind them.

---

## 7. Infrastructure catalogue

`/infrastructure` (and `/fr/infrastructure`) publishes **9 Terraform examples** — the cloud and GitHub settings behind each pipeline of the catalogue, written as code instead of being clicked together. Same discipline × tier matrix as the pipelines, and each stack page is generated from the code at build time:

|               | Startup (1–15 engineers)                                                                                          | Scale-up (15–150)                                                                                                       | Enterprise (150+)                                                                                                                          |
| ------------- | ----------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| **DevOps**    | [A Cloud Run service and its keyless delivery](catalog/infrastructure/devops/startup/README.md)                   | [Two EKS environments and their gates](catalog/infrastructure/devops/scaleup/README.md)                                 | [Separate accounts, private clusters, GitOps and change control](catalog/infrastructure/devops/enterprise/README.md)                       |
| **DevSecOps** | [An AWS account baseline and the repository's security gates](catalog/infrastructure/devsecops/startup/README.md) | [An audited, continuously checked account and a code-scanning gate](catalog/infrastructure/devsecops/scaleup/README.md) | [Org-wide detection, an immutable log archive, guardrails no account can lift](catalog/infrastructure/devsecops/enterprise/README.md)      |
| **MLOps**     | [A model service, its keyless delivery and its prediction log](catalog/infrastructure/mlops/startup/README.md)    | [A model registry, versioned data and two serving environments](catalog/infrastructure/mlops/scaleup/README.md)         | [A project per trust boundary, private GPU clusters, ephemeral runners, GitOps serving](catalog/infrastructure/mlops/enterprise/README.md) |

**What a stack page contains** (all read from the `.tf` files at build time):

- **Overview** — what the stack creates, the problem it solves, how it works, with a glossary.
- **Change workflow graph** — the jobs that check, plan and apply the infrastructure, computed from the example's own workflow files.
- **Resource inventory** — every Terraform root (each with its own state), in apply order, with the resource and data-source blocks it declares, directly and through its modules.
- **Highlighted source** — every file, exactly as committed, loaded when the reader opens it ([design](docs/catalog/file-delivery-design.md)).

**How the examples are checked** (CI, `catalog-iac` job): `scripts/lint-iac.sh` runs `terraform fmt`, `terraform validate` on every root, `terraform test` (mock providers, no cloud account), TFLint, Trivy config scanning, Checkov and conftest policy tests per example; the example workflows are linted by `scripts/lint-catalog.sh` like the pipelines. All twelve stacks are **statically validated**. Three are also **executed**: applied to a real cloud account, with their pipelines, by following their tutorials. Two ran on Google Cloud: DevOps · Startup ([evidence](https://github.com/cyberpunk042/devops-startup-demo)) and MLOps · Startup ([evidence](https://github.com/cyberpunk042/mlops-startup-demo)). One ran on AWS: DevSecOps · Startup ([evidence](https://github.com/cyberpunk042/devsecops-startup-demo)). A `catalog.yaml` may say `status: executed` only with an `evidence` link to such a run; the schema refuses one without the other. Each README states its validation status.

Every stack uses remote state with locking and encryption, keyless CI identity (OIDC), separate plan and apply identities, and plan-on-pull-request — the control lists live in each discipline's `catalog.yaml` and are compared against the full list on the page.

---

## 8. CI/CD and security pipeline

```mermaid
flowchart LR
  Q["quality<br/>format · types · lint · tests · build · verify"]
  S["secrets<br/>Gitleaks · TruffleHog"]
  T["sast<br/>CodeQL (TS, Actions) · Semgrep"]
  C["sca<br/>Dependency Review · OSV-Scanner"]
  G{{"security-gate"}}
  B["pages-build<br/>(main only)"]
  D["deploy<br/>github-pages env"]
  K["catalog · catalog-ml<br/>lint 9 examples · ML tests"]
  I["catalog-iac<br/>fmt · validate · test · TFLint · Trivy · Checkov"]
  M["smoke<br/>Playwright: hydration · CSP · navigation · 404"]
  Q & K & I & M & S & T & C --> G --> D
  B --> D
```

| Job                | Runs on               | Gate                                                                                              | Permissions                                |
| ------------------ | --------------------- | ------------------------------------------------------------------------------------------------- | ------------------------------------------ |
| `quality`          | PR, push, merge queue | Any step failure                                                                                  | `contents: read`                           |
| `catalog`          | all                   | actionlint, ShellCheck or zizmor finding in any example, or zizmor on this repository's workflows | `contents: read`                           |
| `catalog-ml`       | all (matrix × 3)      | ruff or pytest failure in an MLOps example                                                        | `contents: read`                           |
| `catalog-iac`      | all                   | fmt, validate, test, TFLint, Trivy, Checkov or conftest failure in a Terraform example            | `contents: read`                           |
| `smoke`            | all                   | Any Playwright failure against the Pages emulation (see below)                                    | `contents: read`                           |
| `secrets`          | all                   | Any Gitleaks finding in range; TruffleHog **verified** secret                                     | `contents: read`, `security-events: write` |
| `sast`             | all                   | Semgrep `ERROR`; CodeQL via ruleset (§10)                                                         | + `actions: read`                          |
| `sca`              | all                   | Dependency Review: new vuln ≥ high or denied licence (PRs); OSV report-only                       | + `pull-requests: write`                   |
| `security-gate`    | all                   | Every stage must be `success`                                                                     | none                                       |
| `pages-build`      | push to `main`        | Build + verify with real Pages coordinates                                                        | `contents: read`, `pages: read`            |
| `deploy`           | push to `main`        | Needs `security-gate` **and** `pages-build`                                                       | `pages: write`, `id-token: write`          |
| `security-nightly` | daily 07:17 UTC       | Full-history secrets; full SCA inventory                                                          | as above                                   |

Hardening that applies to every job: `permissions: {}` at workflow root, `persist-credentials: false`, all actions pinned to full commit SHAs (Dependabot-managed, 7-day cooldown), scanner binaries SHA-256 verified, and `npm ci --ignore-scripts` (no dependency lifecycle scripts run in CI).

**The smoke suite** (`tests/smoke/`, `npm run test:smoke`) runs the production build against `scripts/preview.ts`, the local GitHub Pages emulation (it also refuses hidden paths, which the Pages artifact never contains), in headless Chromium (Playwright, pinned in the lockfile): every one of the 120 prerendered routes must return 200 and hydrate with zero console errors and zero CSP violations; client navigation and EN↔FR switching must not reload the document, and switching language keeps the reader's place (the same element at the same spot, by mouse or keyboard; Back returns to the exact position) while focusing a link in the sticky header never scrolls the page; unknown URLs must serve the localized 404 with status 404; and the sitemap and Open Graph artefacts must be present and complete. Selecting text in the page content shows a small toolbar that opens Claude or ChatGPT in a new tab with the passage and the page's address (at the nearest heading) pre-filled; nothing is sent until the reader sends it (`app/components/SelectionAsk.tsx`, `askAi.ts`, tested in `tests/smoke/selection-ask.spec.ts`). Further tests cover the catalogue pages: every card says for whom (size and headcount), what it is (kind, jobs or roots), why it exists and how it works, with one link per card; the switcher keeps the reader's section, the contents list marks the section being read, and the Files section loads a file's code only when it is opened (also through a link, on failure, and without JavaScript).

**Why the container, publish and DAST stages are absent:** this is a static site with no image and no runtime. Those stages remain in the [DevSecOps — Enterprise example](catalog/pipelines/devsecops/enterprise/README.md), where they apply.

### Pinned actions (resolved from upstream tags on 2026-12-16)

| Action                           | Version | Commit SHA                                 |
| -------------------------------- | ------- | ------------------------------------------ |
| actions/checkout                 | v7.0.1  | `3d3c42e5aac5ba805825da76410c181273ba90b1` |
| actions/setup-node               | v7.2.0  | `8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce` |
| actions/configure-pages          | v6.0.0  | `45bfe0192ca1faeb007ade9deae92b16b8254a0d` |
| actions/upload-pages-artifact    | v5.0.0  | `fc324d3547104276b827a68afc52ff2a11cc49c9` |
| actions/deploy-pages             | v5.0.1  | `368f82528645a54fb793d4d04e342629a3f51346` |
| github/codeql-action             | v4.39.7 | `536ab0cf61cdc964bbc218ac93b5274e7c297b2c` |
| actions/dependency-review-action | v5.0.1  | `bbc44d14a204704ccc493733616cd1e93a0321ec` |

---

## 9. Security controls of the site itself

| Control                    | Implementation                                                                                                                                                                                                              | Enforced by                                                    |
| -------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| Content Security Policy    | `default-src 'none'; script-src 'self' 'sha256-…'; style-src 'self'; img-src 'self' data:; connect-src 'self'; base-uri 'self'; form-action 'none'; upgrade-insecure-requests`, injected per page, placed before any script | `scripts/verify-build.ts`, `tests/csp.test.ts`                 |
| No inline styles           | Components use classes only, so `style-src` needs no `'unsafe-inline'`                                                                                                                                                      | CSP itself (violations would surface in the browser check)     |
| No third-party requests    | System fonts, local SVG favicon, no analytics                                                                                                                                                                               | CSP `default-src 'none'`                                       |
| No source / metadata leaks | Source maps off; `.vite/` manifest removed; `.server` modules never bundled                                                                                                                                                 | `verify-build.ts`                                              |
| Code fragments             | Each catalogue file's code is a fragment of the highlighter's `<span class="pl-…">` markup only, fetched from the same origin (`connect-src 'self'`) and inserted under the page's own CSP                                  | `verify-build.ts` (tag allowlist), `tests/smoke/files.spec.ts` |
| Referrer policy            | `strict-origin-when-cross-origin` meta                                                                                                                                                                                      | —                                                              |
| External links             | `rel="noreferrer"`                                                                                                                                                                                                          | —                                                              |
| PII minimisation           | No phone number published                                                                                                                                                                                                   | `tests/content.test.ts`                                        |

**Limits of a `<meta>` CSP (stated, not ignored):** browsers ignore `frame-ancestors`, `report-uri`/`report-to` and `sandbox` in `<meta>`, so clickjacking protection and violation reporting are not available on GitHub Pages. Putting a CDN or proxy (for example Cloudflare) in front of a custom domain would allow real response headers.

---

## 10. One-time GitHub setup

These are repository settings and cannot be set from code:

| #   | Setting                                              | Value                                                                                    |
| --- | ---------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| 1   | **Settings → Pages → Build and deployment → Source** | **GitHub Actions**                                                                       |
| 2   | Settings → Environments → `github-pages`             | Deployment branches: `main` only (created on first deploy; verify it)                    |
| 3   | Ruleset on `main`                                    | Require status check **`security-gate`**; require PR                                     |
| 4   | Ruleset on `main`: code scanning                     | "Require code scanning results": CodeQL, security alerts **High or higher**              |
| 5   | Actions → General                                    | Default `GITHUB_TOKEN` permissions **read-only**; require approval for fork PR workflows |
| 6   | Actions policy                                       | "Require actions to be pinned to a full-length commit SHA"                               |
| 7   | Code security                                        | Dependency graph and Dependabot alerts enabled (free on public repos)                    |

---

## 11. Validation performed & known limitations

### Validated locally in this build

> The Playwright, route-count and linter-version rows below are the original
> build-time snapshot (before the infrastructure catalogue landed); they are
> kept as the record of that validation. Rows marked **2026-12-18** were
> re-verified after the IaC catalogue shipped.

| Check                                                      | Result                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| ---------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `npm run verify` from a clean `npm ci --ignore-scripts`    | format, typecheck, lint (`strictTypeChecked`), unit tests, build: all pass (**2026-12-18**: 115 tests in 10 files, incl. catalogue schema/pinning/graph, Terraform parsing, README standard; **2026-12-19**: 187 tests in 15 files)                                                                                                                                                                                                                                                                             |
| `verify-build`                                             | Prerendered routes + 404.html; HTML files with matching hashed CSP; no maps or metadata; all URLs under `/portfolio/` (**2026-12-18**: 76 prerendered routes, up from 50 with the infrastructure catalogue; **2026-12-19**: also unique ids on every page, 2,724 in-site fragment links resolved, 753 code fragments for 1,506 file entries, page budget of 400 KB HTML and 150 KB `.data`, no hidden path that the Pages artifact would drop; **2026-12-26**: 120 prerendered routes and 1,062 code fragments) |
| Chromium (Playwright) against the Pages-emulating server   | All routes (incl. catalogue pages) hydrate with **zero console errors and zero CSP violations**; client navigation and EN↔FR switch with **0 full reloads**; `<html lang>` follows the locale; canonical URLs correct; unknown URLs render the localized 404 _(original build snapshot; infrastructure pages not browser-tested yet)_                                                                                                                                                                           |
| HTTP statuses                                              | Deep links 200, unknown paths 404, `/portfolio` → 301                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| Live site check (**2026-12-18**)                           | `https://cyberpunk042.github.io/portfolio/` and `/fr/` return 200; `/infrastructure/devops/startup/` returns 200 with the correct title                                                                                                                                                                                                                                                                                                                                                                         |
| `actionlint` 1.7.12 + `shellcheck` 0.11.0 on all workflows | clean                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| `scripts/lint-catalog.sh` on all 9 pipeline examples       | actionlint 1.7.12, ShellCheck 0.11.0, zizmor 1.33.1 (offline), every action pinned to a full SHA: clean                                                                                                                                                                                                                                                                                                                                                                                                         |
| `scripts/lint-iac.sh` on all 9 Terraform examples          | fmt, validate, terraform test (mock providers), TFLint, Trivy, Checkov: clean in CI (`catalog-iac` job)                                                                                                                                                                                                                                                                                                                                                                                                         |
| MLOps example test suites (ruff + pytest)                  | startup 11, scale-up 15, enterprise 30 tests pass; scale-up and enterprise registry tests run against a real MLflow server                                                                                                                                                                                                                                                                                                                                                                                      |
| Gitleaks 8.30.1 (checksum-verified) on the working tree    | no leaks                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| `npm audit`                                                | 0 vulnerabilities                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |

Defects found and fixed during that validation: SPA fallback and basename layout incompatible with Pages; canonical URLs ending in `.data`; a React hydration error on French unknown URLs; lint running before route typegen on clean installs.

### Not validated here: verify on the first run

| Item                                                                        | Why                                                                    |
| --------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| The workflows end to end on GitHub-hosted runners, and the Pages deployment | No runner in this environment; requires the §10 settings               |
| OSV-Scanner                                                                 | `api.osv.dev` is not reachable from this build environment; runs in CI |

### Known limitations

1. **`<meta>` CSP limits** (see §9).
2. **The prerender path list is explicit** (`routes.manifest.ts`). That is deliberate: a new page is a manifest change, and `verify-build` fails if a listed page is missing.
3. **Unknown project slugs** reached by client-side navigation request a `.data` file that does not exist (one expected 404 in the network log) before the 404 view renders.

---

## 12. Roadmap

| Priority | Item                                                                                  |
| -------- | ------------------------------------------------------------------------------------- |
| P1       | Lighthouse CI budget (performance, accessibility ≥ 95)                                |
| P2       | Run selected catalogue examples end to end in sandbox repositories and cloud accounts |
| P3       | Custom domain behind a header-capable proxy for full CSP and `frame-ancestors`        |

Shipped since the last revision of this roadmap: the **IaC catalogue** (9 Terraform examples, `catalog-iac` CI job, `/infrastructure` pages in EN and FR); `sitemap.xml` generated from `prerenderPaths`, and an Open Graph card (`og-image.png`; `og:image` + `twitter:card` on every page) — both gated by `verify-build`; the **Playwright smoke suite** in CI (`smoke` job: all 76 routes hydrate with zero console errors and zero CSP violations against the Pages emulation, client navigation without reload, localized 404s, sitemap and OG artefacts). The mobile header no longer wraps: one row for the name and language, one scrollable row of links with edge fades (UX-7, measured 89 px at 390 px; see [docs/ux](docs/ux/ux-audit.md)).

---

### References

- React Router: Pre-Rendering (`ssr:false`, SPA fallback): https://github.com/remix-run/react-router/blob/main/docs/how-to/pre-rendering.md
- React Router: SPA mode: https://github.com/remix-run/react-router/blob/main/docs/how-to/spa.md
- React Router: `react-router.config.ts`: https://github.com/remix-run/react-router/blob/main/docs/api/framework-conventions/react-router.config.ts.md
- `actions/deploy-pages` (permissions, environment): https://github.com/actions/deploy-pages
- `actions/configure-pages` outputs: https://github.com/actions/configure-pages
- The 404.html SPA workaround and its 404-status drawback: https://github.com/rafgraph/spa-github-pages
