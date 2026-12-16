# Portfolio — DevSecOps · Platform · Full-Stack

> **Request (verbatim):** "I would like to start a DevSecOps, Fullstack, Platform portfolio. I will need to be SPA and we can host it as Github Pages"

Personal portfolio of **Jean Fortin-Moreau**, built as a **prerendered single-page application** and hosted on **GitHub Pages**. Its delivery pipeline uses the same security discipline it describes: the secrets, SAST and SCA stages are the reusable workflows from the [DevSecOps pipeline case study](case-studies/devsecops-pipeline/docs/DEVSECOPS-PIPELINE.md), used unchanged.

|                              |                                                                                                      |
| ---------------------------- | ---------------------------------------------------------------------------------------------------- |
| **Live URL (once deployed)** | `https://cyberpunk042.github.io/portfolio/`                                                          |
| **Stack**                    | React 19 · React Router 8 (framework mode, `ssr:false` + prerender) · Vite 8 · TypeScript 6 (strict) |
| **Locales**                  | English (`/`) · French (`/fr`), typed for parity                                                     |
| **Hosting**                  | GitHub Pages, deployed by GitHub Actions (no `gh-pages` branch)                                      |
| **Required check**           | `security-gate`                                                                                      |
| **Versions current as of**   | 2026-12-16                                                                                           |

![Home page, dark theme](docs/screenshots/01-home-dark.png)

---

## Table of contents

1. [Architecture](#1-architecture)
2. [Architecture decisions](#2-architecture-decisions)
3. [Repository layout](#3-repository-layout)
4. [Local development](#4-local-development)
5. [Content model & editing](#5-content-model--editing)
6. [CI/CD and security pipeline](#6-cicd-and-security-pipeline)
7. [Security controls of the site itself](#7-security-controls-of-the-site-itself)
8. [One-time GitHub setup](#8-one-time-github-setup)
9. [Validation performed & known limitations](#9-validation-performed--known-limitations)
10. [Roadmap](#10-roadmap)

---

## 1. Architecture

```mermaid
flowchart LR
  subgraph Build["npm run build (Node, build time)"]
    C["app/content/*.server.ts<br/>typed EN/FR content"] --> L["route loaders"]
    L --> P["prerender: 24 routes<br/>HTML + .data per route"]
    P --> F["buildEnd<br/>1. SPA fallback → 404.html<br/>2. flatten basename dir<br/>3. hashed CSP per page"]
  end
  F --> V["verify-build<br/>coverage · CSP · leaks · base path"]
  V --> A[("Pages artifact<br/>build/client")]
  A --> GHP["GitHub Pages<br/>/portfolio/"]
  GHP -->|"deep link: real HTML, 200"| B["Browser"]
  B -->|"hydrate → SPA; client nav fetches *.data"| B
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
  routes/                     # home, projects, project/:slug, experience, skills, contact, not-found
  components/                 # SiteHeader, SiteFooter, ProjectCard, Blocks, PipelineDiagram, Tags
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
  verify-build.ts             # post-build gate (see §7)
  preview.ts                  # local server that behaves like GitHub Pages
tests/                        # Vitest: routes, content parity, CSP, formatting
case-studies/devsecops-pipeline/   # reference implementation, verbatim (not executed here)
.github/
  workflows/ci.yml            # quality + security stages → security-gate → Pages deploy
  workflows/security-nightly.yml
  workflows/_secrets.yml, _sast.yml, _sca.yml   # reusable, identical to the case study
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

Content sources: the CV (professional experience, skills, projects, stated verbatim or condensed) and the pipeline's own architecture document. Employer work is described only at the level stated on the CV; no metrics were invented.

---

## 6. CI/CD and security pipeline

```mermaid
flowchart LR
  Q["quality<br/>format · types · lint · tests · build · verify"]
  S["secrets<br/>Gitleaks · TruffleHog"]
  T["sast<br/>CodeQL (TS, Actions) · Semgrep"]
  C["sca<br/>Dependency Review · OSV-Scanner"]
  G{{"security-gate"}}
  B["pages-build<br/>(main only)"]
  D["deploy<br/>github-pages env"]
  Q & S & T & C --> G --> D
  B --> D
```

| Job                | Runs on               | Gate                                                                        | Permissions                                |
| ------------------ | --------------------- | --------------------------------------------------------------------------- | ------------------------------------------ |
| `quality`          | PR, push, merge queue | Any step failure                                                            | `contents: read`                           |
| `secrets`          | all                   | Any Gitleaks finding in range; TruffleHog **verified** secret               | `contents: read`, `security-events: write` |
| `sast`             | all                   | Semgrep `ERROR`; CodeQL via ruleset (§8)                                    | + `actions: read`                          |
| `sca`              | all                   | Dependency Review: new vuln ≥ high or denied licence (PRs); OSV report-only | + `pull-requests: write`                   |
| `security-gate`    | all                   | Every stage must be `success`                                               | none                                       |
| `pages-build`      | push to `main`        | Build + verify with real Pages coordinates                                  | `contents: read`, `pages: read`            |
| `deploy`           | push to `main`        | Needs `security-gate` **and** `pages-build`                                 | `pages: write`, `id-token: write`          |
| `security-nightly` | daily 07:17 UTC       | Full-history secrets; full SCA inventory                                    | as above                                   |

Hardening that applies to every job: `permissions: {}` at workflow root, `persist-credentials: false`, all actions pinned to full commit SHAs (Dependabot-managed, 7-day cooldown), scanner binaries SHA-256 verified, and `npm ci --ignore-scripts` (no dependency lifecycle scripts run in CI).

**Why the container, publish and DAST stages are absent:** this is a static site with no image and no runtime. Those stages remain in the case study, where they apply.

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

## 7. Security controls of the site itself

| Control                    | Implementation                                                                                                                                                                                                              | Enforced by                                                |
| -------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| Content Security Policy    | `default-src 'none'; script-src 'self' 'sha256-…'; style-src 'self'; img-src 'self' data:; connect-src 'self'; base-uri 'self'; form-action 'none'; upgrade-insecure-requests`, injected per page, placed before any script | `scripts/verify-build.ts`, `tests/csp.test.ts`             |
| No inline styles           | Components use classes only, so `style-src` needs no `'unsafe-inline'`                                                                                                                                                      | CSP itself (violations would surface in the browser check) |
| No third-party requests    | System fonts, local SVG favicon, no analytics                                                                                                                                                                               | CSP `default-src 'none'`                                   |
| No source / metadata leaks | Source maps off; `.vite/` manifest removed; `.server` modules never bundled                                                                                                                                                 | `verify-build.ts`                                          |
| Referrer policy            | `strict-origin-when-cross-origin` meta                                                                                                                                                                                      | —                                                          |
| External links             | `rel="noreferrer"`                                                                                                                                                                                                          | —                                                          |
| PII minimisation           | No phone number published                                                                                                                                                                                                   | `tests/content.test.ts`                                    |

**Limits of a `<meta>` CSP (stated, not ignored):** browsers ignore `frame-ancestors`, `report-uri`/`report-to` and `sandbox` in `<meta>`, so clickjacking protection and violation reporting are not available on GitHub Pages. Putting a CDN or proxy (for example Cloudflare) in front of a custom domain would allow real response headers.

---

## 8. One-time GitHub setup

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

## 9. Validation performed & known limitations

### Validated locally in this build

| Check                                                      | Result                                                                                                                                                                                                                                 |
| ---------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `npm run verify` from a clean `npm ci --ignore-scripts`    | format, typecheck, lint (`strictTypeChecked`), 20 unit tests, build: all pass                                                                                                                                                          |
| `verify-build`                                             | 24 prerendered routes + 404.html; 25 HTML files with matching hashed CSP; no maps or metadata; all URLs under `/portfolio/`                                                                                                            |
| Chromium (Playwright) against the Pages-emulating server   | Every route hydrates with **zero console errors and zero CSP violations**; client navigation and EN↔FR switch with **0 full reloads**; `<html lang>` follows the locale; canonical URLs correct; unknown URLs render the localized 404 |
| HTTP statuses                                              | Deep links 200, unknown paths 404, `/portfolio` → 301                                                                                                                                                                                  |
| `actionlint` 1.7.12 + `shellcheck` 0.11.0 on all workflows | clean                                                                                                                                                                                                                                  |
| Gitleaks 8.30.1 (checksum-verified) on the working tree    | no leaks                                                                                                                                                                                                                               |
| `npm audit`                                                | 0 vulnerabilities                                                                                                                                                                                                                      |

Defects found and fixed during that validation: SPA fallback and basename layout incompatible with Pages; canonical URLs ending in `.data`; a React hydration error on French unknown URLs; lint running before route typegen on clean installs.

### Not validated here: verify on the first run

| Item                                                                        | Why                                                                    |
| --------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| The workflows end to end on GitHub-hosted runners, and the Pages deployment | No runner in this environment; requires the §8 settings                |
| OSV-Scanner                                                                 | `api.osv.dev` is not reachable from this build environment; runs in CI |

### Known limitations

1. **`<meta>` CSP limits** (see §7).
2. **The prerender path list is explicit** (`routes.manifest.ts`). That is deliberate: a new page is a manifest change, and `verify-build` fails if a listed page is missing.
3. **Unknown project slugs** reached by client-side navigation request a `.data` file that does not exist (one expected 404 in the network log) before the 404 view renders.
4. **No end-to-end tests in CI yet.** The browser checks above were run manually (see roadmap).

---

## 10. Roadmap

| Priority | Item                                                                                                |
| -------- | --------------------------------------------------------------------------------------------------- |
| P1       | Playwright smoke suite in CI against `npm run preview` (hydration, CSP violations, navigation, 404) |
| P1       | Lighthouse CI budget (performance, accessibility ≥ 95)                                              |
| P2       | Move `case-studies/devsecops-pipeline` to its own repository and run it end to end on a sandbox     |
| P2       | `sitemap.xml` generated from `prerenderPaths`; Open Graph image                                     |
| P2       | Mobile header refinement (navigation wraps at 390 px)                                               |
| P3       | Custom domain behind a header-capable proxy for full CSP and `frame-ancestors`                      |

---

### References

- React Router: Pre-Rendering (`ssr:false`, SPA fallback): https://github.com/remix-run/react-router/blob/main/docs/how-to/pre-rendering.md
- React Router: SPA mode: https://github.com/remix-run/react-router/blob/main/docs/how-to/spa.md
- React Router: `react-router.config.ts`: https://github.com/remix-run/react-router/blob/main/docs/api/framework-conventions/react-router.config.ts.md
- `actions/deploy-pages` (permissions, environment): https://github.com/actions/deploy-pages
- `actions/configure-pages` outputs: https://github.com/actions/configure-pages
- The 404.html SPA workaround and its 404-status drawback: https://github.com/rafgraph/spa-github-pages
