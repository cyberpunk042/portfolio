# Catalogue file delivery: design

|               |                                                                                                                                       |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| **Scope**     | How the **Files** section of the 18 catalogue pages (9 pipelines, 9 infrastructure stacks) gets each file's highlighted code to the reader |
| **Builds on** | [`iac-design.md`](./iac-design.md) §8 (site), [`docs/ux/`](../ux) (UX-4 file groups, UX-15 README links to files)                      |
| **Date**      | 2026-12-18 (proposed), 2026-12-19 (implemented)                                                                                                                            |
| **Status**    | Accepted; implemented. §7 holds the figures measured on the real build; §12 records a defect found live and its fix                                                                                 |

## 1. Goal

> "what else can we improve now ?"
>
> "do what is best"

A browser sweep of all 76 routes found no errors (the one defect it found, a duplicate anchor, is fixed separately). The largest remaining problem is **page weight**: every catalogue page sends the highlighted code of every file **twice**. The Enterprise infrastructure pages are about 2.4 MB of HTML with about 25,000 elements. This document measures the problem, compares the options, and recommends one. The recommendation (option B) was approved ("Implement option B") and is implemented; §7 compares the real build before and after.

## 2. How files reached the reader before this change

1. At build time, `catalog.server.ts` lists each example's files with `git ls-files` and highlights each one into HTML (`highlight(text, language)`).
2. The route loader (`view.server.ts`: `pipelineView`, `stackView`) returns `files`: path, language, line count **and `html`**.
3. `FilesSection` (`ExampleSections.tsx`) renders one closed `<details>` per file, with the code inside: `<code dangerouslySetInnerHTML={{ __html: f.html }} />`.
4. React Router prerenders each page (`ssr: false`), producing two artefacts:
   - `index.html`, which holds the rendered code **and** the loader data again, serialised in an inline script for hydration;
   - `<page>.data`, the same loader data, fetched when the reader arrives by client navigation (the switcher, the breadcrumb, any in-site link).

So every file's highlighted HTML is shipped once as markup and once as escaped text inside the page, and a third time in `.data`. The two locales each get their own copy, although the code is identical in English and French.

## 3. Measurements

All numbers come from the production build of `main` at the merge of PR 24 (`npm run build`).

### 3.1 Every catalogue page

| Page | HTML KB | gzip KB | Visible code KB | Hydration data in HTML KB | `.data` KB | `.data` gzip KB | Elements |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| pipelines/devops/startup | 154 | 32 | 27 | 83 | 57 | 15 | 1,472 |
| pipelines/devops/scaleup | 230 | 41 | 52 | 126 | 86 | 19 | 2,203 |
| pipelines/devops/enterprise | 301 | 50 | 72 | 170 | 114 | 23 | 2,865 |
| pipelines/devsecops/startup | 142 | 30 | 26 | 76 | 52 | 13 | 1,353 |
| pipelines/devsecops/scaleup | 240 | 42 | 57 | 131 | 91 | 19 | 2,199 |
| pipelines/devsecops/enterprise | 467 | 77 | 120 | 266 | 181 | 36 | 4,250 |
| pipelines/mlops/startup | 516 | 89 | 168 | 299 | 207 | 41 | 4,197 |
| pipelines/mlops/scaleup | 1,238 | 257 | 471 | 698 | 539 | 125 | 6,625 |
| pipelines/mlops/enterprise | 1,885 | 359 | 721 | 1,079 | 812 | 175 | 11,022 |
| infrastructure/devops/startup | 451 | 58 | 131 | 264 | 170 | 26 | 4,615 |
| infrastructure/devops/scaleup | 1,399 | 142 | 471 | 826 | 520 | 62 | 15,218 |
| infrastructure/devops/enterprise | 2,374 | 226 | 800 | 1,436 | 902 | 105 | 25,173 |
| infrastructure/devsecops/startup | 833 | 93 | 255 | 507 | 321 | 43 | 8,586 |
| infrastructure/devsecops/scaleup | 1,195 | 130 | 380 | 732 | 462 | 60 | 12,238 |
| infrastructure/devsecops/enterprise | 1,972 | 191 | 650 | 1,211 | 761 | 88 | 20,178 |
| infrastructure/mlops/startup | 547 | 70 | 160 | 324 | 209 | 32 | 5,534 |
| infrastructure/mlops/scaleup | 1,326 | 142 | 430 | 803 | 509 | 64 | 13,590 |
| infrastructure/mlops/enterprise | 2,421 | 243 | 821 | 1,473 | 928 | 112 | 24,964 |

"Elements" counts opening tags in the prerendered HTML. For the whole site, the build is **51 MB**, of which **25 MB** is the French copy.

### 3.2 What the payload is made of

The share of file HTML in each page's content (from the loaded catalogue, English):

| Example | Files | Source lines | File HTML KB | README KB | Graphs KB |
| --- | ---: | ---: | ---: | ---: | ---: |
| pipelines/mlops/enterprise | 55 | 6,639 | 717 | 48 | 2 |
| infrastructure/devops/enterprise | 124 | 6,680 | 787 | 69 | 3 |
| infrastructure/devsecops/enterprise | 69 | 4,954 | 643 | 67 | 2 |
| infrastructure/mlops/enterprise | 107 | 6,750 | 811 | 69 | 3 |
| infrastructure/devops/startup | 26 | 1,166 | 126 | 33 | 1 |

File HTML is **85–92 %** of the content of every large page. Highlighting costs about **120 bytes per source line**, and the hydration copy is about **1.8×** the visible code, because of escaping.

### 3.3 What it costs the reader

These are measured, not estimated. A phone-sized viewport (390 × 844) and 4× CPU throttling in Chromium, on the local Pages emulation:

| Page | Largest paint | Main thread blocked (sum of long tasks over 50 ms) | Elements |
| --- | ---: | ---: | ---: |
| Home | 352 ms | 41 ms | 258 |
| pipelines/devops/startup | 268 ms | 131 ms | 1,466 |
| infrastructure/devops/startup | 300 ms | 91 ms | 4,609 |
| infrastructure/mlops/enterprise | 216 ms | 164 ms | 24,958 |

To be honest about the size of the problem: **the pages are not slow** on this measure. Closed `<details>` content is not laid out, and the first paint comes from prerendered HTML. The real costs are elsewhere:

- **Data per page switch.** Using the switcher downloads up to 928 KB raw (112 KB gzip), and most of it is code the reader may never open.
- **Element count.** Lighthouse [warns above about 800 elements in `body` and reports an error above about 1,400](https://developer.chrome.com/docs/lighthouse/performance/dom-size). The Enterprise infrastructure pages have about 25,000. Every element costs memory, and style recalculation touches all of them.
- **Hydration.** React has to parse and decode about 1.5 MB of serialised data before the page is interactive.
- **Growth.** Each stack added makes this worse in proportion to its line count. Nothing in the build limits it.

## 4. Constraints any option must keep

| # | Constraint | Where it comes from |
| --- | --- | --- |
| C1 | Static hosting on GitHub Pages: no runtime server | `react-router.config.ts` (`ssr: false`) |
| C2 | Hash-based CSP, no `unsafe-inline`; `connect-src 'self'` | `scripts/csp.ts`, `verify-build` check 3 |
| C3 | Deep links to a file (`#file-…`) open that file | `useOpenTargetedFile` in `ExampleSections.tsx` |
| C4 | README links to a file land on its entry (UX-15) | `markdown.server.ts`, `tests/catalog.test.ts`, `verify-build` check 7 |
| C5 | File and folder anchors stay unique and stable | `fileAnchor`, `groupAnchor`, `verify-build` check 6 |
| C6 | The switcher carries the reader's section, including Files groups | `carrySection.ts` |
| C7 | The page stays readable without JavaScript | Prerendering; the UX audits |
| C8 | Build-time highlighting: no highlighter shipped to the browser | `highlight()` in `catalog.server.ts` |

## 5. Options considered

| Option | What it is | Result | Verdict |
| --- | --- | --- | --- |
| **A. Keep as is, add a budget** | Change nothing; fail the build above a size limit | Stops growth; fixes nothing | Rejected as a fix. The budget is kept as a guard (§6.8) |
| **B. Fragments loaded on open** | The page carries file metadata only. Each file's highlighted HTML is a static fragment, fetched when its `<details>` opens | −89 % HTML, −90 % `.data`, −87 % elements (§7) | **Recommended** |
| C. Code in the HTML but not in the data | Prerender the code, drop it from the loader data, and on hydration read the code back out of the existing DOM | Saves the duplicate only; element count unchanged | Rejected. It relies on React not patching a hydration mismatch inside `dangerouslySetInnerHTML`: a fragile, undocumented behaviour |
| D. A page per file | Prerender `/…/files/<path>` for each of the 753 files × 2 locales; the stack page links to them | Light pages; every file indexable | Rejected as the main view. The reader leaves the page to read a file, losing the side-by-side reading UX-4 built. The build grows by about 1,500 pages |
| E. Raw text, highlighted in the browser | Ship source text (about 3× smaller than highlighted HTML) and a highlighter | Smaller data | Rejected. It breaks C8, adds a large JS dependency, and costs CPU on phones |
| F. One bundle per example | One static JSON per example with every file, loaded on first open | Fewer requests | Rejected. The first open downloads every file (up to 811 KB), which moves the cost rather than removing it |

## 6. Recommended design: fragments loaded on open (option B)

### 6.1 Fragment files

- **What:** one static file per catalogue file, holding exactly the HTML `highlight()` produces today. No `<html>`, `<head>` or scripts.
- **URL:** `/portfolio/catalog-files/<collection>/<discipline>/<tier>/<file anchor>.html`, for example `/portfolio/catalog-files/infrastructure/mlops/enterprise/file-bootstrap-main-tf.html`. The first release named fragments after the file path, and every fragment under a dot-segment was missing from the live site; see §12.
- **Locale-independent:** code is the same in English and French, so there is one copy, not two.
- **How it is built:** a React Router resource route (`catalog-files/*`, a loader with no component) that returns `new Response(html, { headers: { "Content-Type": "text/html; charset=utf-8" } })`, with every fragment path in the prerender list. React Router writes prerendered resource routes as static files.
  - **Spike result:** all 753 fragments prerendered; the whole build took about 11 s.

### 6.2 One source of truth for the file list

The prerender list must contain exactly the files the catalogue shows.
- `listFiles` (the `git ls-files` call in `catalog.server.ts`) moves to a plain-Node module, loadable by the build config the same way `routes.manifest.ts` is.
- Both the catalogue loader and the prerender list call it. No second, hand-kept list.
- `verify-build` checks both directions: each file entry on a page has a fragment, and each fragment belongs to an entry.

### 6.3 Loader data

`files` keeps `path`, `language` and `lines`, plus a `fragment` URL and a `source` link to the file on GitHub (`FileView` in `view.server.ts`). It no longer carries `html`.

### 6.4 The Files section

| Moment | Behaviour |
| --- | --- |
| Page load | Each file is a closed `<details>` with its summary (path, language, line count), exactly as today |
| The reader opens a file | On the first `toggle` to open, fetch the fragment once and keep it in component state; later opens reuse it |
| While loading | The panel shows "Loading the file…" in a `role="status"` line with `aria-busy="true"`, so screen readers announce it |
| The request fails | A short message and a link to the file on GitHub (`source`), which works whatever the cause |
| Deep link `#file-…` or README link (C3, C4) | `useOpenTargetedFile` already opens the targeted `<details>`; that open triggers the same fetch. The summary does not move when the code arrives, because the code appears below it |
| Switcher (C6) | Unchanged: anchors and group ids stay in the page |

### 6.5 Without JavaScript (C7)

The `<details>` still opens. Instead of code, it holds a link: "Open this file on GitHub". The README, the inventory, the graphs and the file list stay fully readable. Search engines index the explanations; the code itself is on GitHub. This is an explicit trade-off: today the code is readable on the site without JavaScript; after the change, it is one click away on GitHub.

### 6.6 Security (C2)

- **Same trust as today.** The fragment is inserted with `innerHTML`, as `dangerouslySetInnerHTML` does now. Its content is the same build-time output of the same highlighter, which escapes the source text.
- **Same origin.** The fetch goes to the site's own origin, which `connect-src 'self'` already allows; the policy does not change.
- **Scripts still blocked.** Any script in a fragment would be blocked by the page's CSP. `verify-build` also checks fragment content with an **allowlist**, which is stricter than looking for `<script`: every tag must be `<span class="pl-…">` or `</span>`, the only markup the highlighter emits (measured over all 753 fragments: 131,943 spans, 12 class names, no other tag). An injected `<img onerror=…>` fails the build.
- **Fragments are not documents.** The CSP step (`applyContentSecurityPolicy`) currently treats every `.html` file as a page, and the spike showed it fails on fragments because they have no `<head>`. It skips `catalog-files/` explicitly (`listHtmlFiles` in `scripts/csp.ts`), with a comment that says why. The policy that applies is the one of the page that inserts the fragment.

### 6.7 Build output

- React Router writes a `.data` twin for each prerendered resource route. The spike measured 753 files and 7.7 MB of output nothing uses. `buildEnd` deletes them (`scripts/fragments.ts`), and `verify-build` checks that none remain.
- Fragments are not listed in `sitemap.xml`: they are parts of pages, not pages.

### 6.8 Guards

| Guard | Where | What fails the build or the test |
| --- | --- | --- |
| Fragment coverage | `verify-build` check 8 | A listed file without a fragment, a fragment for no listed file, a file entry on a page that points to no fragment, or a leftover `.data` twin |
| Fragment content | `verify-build` check 9 | Any tag other than `<span class="pl-…">` and `</span>` |
| Page budget | `verify-build` check 10 | Any page's HTML above **400 KB**, or its `.data` above **150 KB**. Worst after the change: 340 KB and 123 KB (§7) |
| No code in the page | Playwright `files.spec.ts` | The page has a `<pre class="code">` before any file is opened, or fetches a fragment on load |
| Opening a file | Playwright | Opening a file shows its highlighted code with no console error; closing and reopening it makes no new request |
| Deep link | Playwright | `/…#file-…` opens that file and shows its code |
| README link | Playwright | Clicking a README link to a file opens it with its code |
| Failure path | Playwright | A blocked fragment request shows the message and the GitHub link |
| Without JavaScript | Playwright | An opened file shows the "Open this file on GitHub" link to the right URL |
| One list | Unit `example-files.test.ts` | The pages' fragment URLs and the prerender list differ by one file, or the list has duplicates |
| Resource route | Unit | A listed file is not answered with its exact highlighted code, or an unknown file, collection, discipline or tier, or a README, gets anything but 404 |

Each guard was shown to fail. The `verify-build` checks were run on a deliberately damaged build (a removed fragment, a `.data` twin, a stray file, a classless span, an injected `<img onerror>`, a page over budget): all six were reported. The four Playwright tests that describe new behaviour fail on the build before this change. The two link tests pass on both builds, which is intended: they guard behaviour that had to survive the change.

### 6.9 Caching

- GitHub Pages serves files with a short cache lifetime (about 10 minutes, to be confirmed on the deployed site). Fragment URLs are not content-hashed.
- So right after a deploy, a reader whose page is still open could open a file and receive the new version of its code. The worst case is code newer than the page's line count, for at most one cache lifetime.
- Content-hashed fragment names would remove this, but they would put a hash map back into the loader data. Not worth it for this case.

## 7. Result

Measured on the real build after the change, with the same method as §3.

### 7.1 Weight

| | Before | After | Change |
| --- | ---: | ---: | ---: |
| infrastructure/mlops/enterprise: HTML | 2,421 KB (243 KB gz) | 312 KB (60 KB gz) | −87 % |
| infrastructure/mlops/enterprise: `.data` | 928 KB (112 KB gz) | 113 KB (27 KB gz) | −88 % |
| infrastructure/mlops/enterprise: elements | 24,964 | 3,348 | −87 % |
| infrastructure/devops/enterprise: HTML | 2,374 KB | 340 KB | −86 % |
| pipelines/mlops/enterprise: HTML | 1,885 KB | 197 KB | −90 % |
| infrastructure/devops/startup: HTML | 451 KB | 130 KB | −71 % |
| Heaviest page: HTML / `.data` | 2,421 KB / 928 KB | 340 KB / 123 KB | |
| Site build | 51 MB | 19 MB, of which 11 MB pages and about 7 MB fragments | −63 % |
| Fragments | none | 753 files, one copy for both locales; median 4 KB, largest 361 KB (`uv.lock`, MLOps Enterprise pipeline) | |

The pages are about 50–60 KB heavier than the spike of §7 in the proposal. Each file entry now carries its fragment URL (`data-fragment`, 12 KB on the heaviest page) and its no-JavaScript GitHub link (25 KB), and both also appear in the loader data. Gzip reduces this repetition to a few KB. Both are needed: the link for readers without JavaScript, the attribute for the coverage check.

### 7.2 Runtime

Medians of 5 runs, old and new builds served side by side and measured alternately (phone viewport 390 × 844, 4× CPU throttling, Chromium):

| Page | Main thread blocked | Load event | Largest paint | JS heap |
| --- | ---: | ---: | ---: | ---: |
| infrastructure/mlops/enterprise | 340 → **134 ms** | 913 → **473 ms** | 404 → **264 ms** | 11.3 → **9.5 MB** |
| infrastructure/devops/startup | 168 → **122 ms** | 418 → **271 ms** | 332 → **260 ms** | 9.5 → 9.5 MB |
| pipelines/devops/startup | 151 → **142 ms** | 328 → **319 ms** | 304 → **300 ms** | 9.5 → 9.5 MB |

A single earlier run had suggested the opposite (blocked time up on every page). Repeated side-by-side runs showed it was noise from a loaded machine, which is why this table uses medians of alternating runs.

## 8. Trade-offs accepted

1. **Find-in-page into closed files.** Chrome [expands closed `<details>` for find-in-page](https://groups.google.com/a/chromium.org/g/blink-dev/c/a6iO__pqI_E), so today Ctrl+F finds text inside files that are not open. After the change it finds only files the reader has opened. Support in [Firefox](https://bugzilla.mozilla.org/show_bug.cgi?id=1724299) and Safari is not confirmed, so for many readers nothing changes. File paths, the README and the inventory stay searchable. If this turns out to matter, a later "Load all files in this folder" control is the remedy, not a reason to keep 25,000 elements.
2. **Code without JavaScript** is on GitHub, not on the site (§6.5).
3. **753 static fragments** (about 7 MB) are added to the build. They are generated, checked both ways by `verify-build`, and never edited by hand.

## 9. Out of scope

- **The remaining element count.** Even after the change, the largest pages keep about 3,300 elements (README, inventory tables, contents list), still above Lighthouse's 1,400. Reducing it means shortening or folding README sections on small screens, which is the separate "long pages on phones" item from round 2 of the UX audit.
- Rewriting the highlighter or changing its output.

## 10. Implementation plan

Each step leaves `npm run verify` and the Playwright suite green.

All five steps are done.

1. ✅ `listFiles` moved to `app/catalog/example-files.ts` (`listExampleFiles`), used by the catalogue loader and the build config. No behaviour change.
2. ✅ The `catalog-files/*` resource route (`app/routes/catalog-file.ts`) and the fragment prerender list (`fragmentPaths`); `.data` twins deleted in `buildEnd`; fragments skipped by the CSP step; `verify-build` checks 8 and 9.
3. ✅ `html` dropped from the loader data (`FileView`). `FileEntry` in `ExampleSections.tsx` fetches on open, with the loading, failure and no-JS states.
4. ✅ The tests of §6.8 and the page budget (`verify-build` check 10).
5. ✅ Re-measured (§7); this document updated.

## 11. Risks

| Risk | Mitigation |
| --- | --- |
| A file is listed on a page but has no fragment | The `verify-build` coverage check, both directions |
| A slow network makes opening a file feel laggy | Fragments are small; there is a loading state. Prefetching on hover or focus can be added if testing shows a need |
| React Router changes how resource routes are prerendered | The coverage check fails the build. The route uses documented APIs only (`loader`, `prerender`) |
| A fragment fetch error stays silent | The failure state is visible and tested |

## 12. Incident: fragments missing from the live site (2026-12-19)

### What happened

After the first release, opening some files on the live site showed "This file could not be loaded." The browser console reported, for example:

> `/portfolio/catalog-files/infrastructure/mlops/startup/infra/.gitignore.html:1  Failed to load resource: the server responded with a status of 404 ()`

**146 of the 753 fragments (19 %)** were missing: every file whose path has a segment starting with a dot. That covers the workflows under `.github/`, and `.gitignore`, `.dockerignore`, `.terraform.lock.hcl`, `.tflint.hcl`. The other 607 loaded.

### Cause

Fragments were named after the file path (`…/.github/workflows/ci.yml.html`). The pinned `actions/upload-pages-artifact` (v5.0.0) builds the Pages artifact with:

```
tar … --exclude=.git --exclude=.github --exclude=.[^/]* .
```

So every path segment starting with a dot is left out of what is deployed. `.github` is excluded even with `include-hidden-files: true`, so that option could not have fixed it.

### Why the checks missed it

Every check ran against `build/client`, which still had the files:
- `verify-build` read the build directory;
- the smoke suite's Pages emulation (`scripts/preview.ts`) served it as-is.

Nothing compared the build with the artifact that is actually deployed. The emulation was faithful on routing (`/x/` → `index.html`, 404s) but not on what the artifact contains.

A second, older defect came to light while testing the new check. `verify-build` ended with `process.exit(1)` straight after printing its report. When stderr is a pipe, as in CI, a long report could be cut off. It now sets `process.exitCode` and lets Node flush the output.

### Fix

| Change | Where |
| --- | --- |
| Fragments are named after the file's **anchor** (`file-dot-github-workflows-ci-yml.html`), which has no dot segment and no character to encode, and is already unique on its page (`verify-build` check 6) | `fragmentPath` in `app/catalog/example-files.ts`; the route maps the name back with `fileAnchor` |
| The Pages emulation answers 404 for any path segment starting with a dot, as the deployed site does | `scripts/preview.ts` |
| `verify-build` check 11: no published path has a segment starting with a dot | `scripts/verify-build.ts` |
| Smoke tests open a `.github/` workflow and a `.gitignore` | `tests/smoke/files.spec.ts` |
| A unit test asserts no fragment path has a dot segment, and only `[a-z0-9/-]` before `.html` | `tests/example-files.test.ts` |

### Proof

| Check | Before the fix | After |
| --- | --- | --- |
| The two dot-file smoke tests, against the faithful emulation | Fail, like the live site | Pass |
| `verify-build` check 11 | 187 hidden entries reported | 0 |
| The build archived with the action's exact `tar` command | 187 entries dropped | All 939 files present: 753 fragments, 76 pages |

### Lesson

A local emulation of a hosting platform has to reproduce what gets **deployed**, not only how it is **served**. The artifact rule is now part of both the emulation and the build check.

## Sources

- React Router, [Pre-rendering](https://github.com/remix-run/react-router/blob/main/docs/how-to/pre-rendering.md): `ssr: false` with `prerender`, the `.data` files, and loaders on prerendered routes. Resource-route prerendering was confirmed by the spike in §6.1 (`Prerender (resource)` in the build log).
- Chrome for Developers, [Avoid an excessive DOM size](https://developer.chrome.com/docs/lighthouse/performance/dom-size): warning above about 800 elements, error above about 1,400.
- Chromium, [Intent to Ship: Auto-expand details elements](https://groups.google.com/a/chromium.org/g/blink-dev/c/a6iO__pqI_E): find-in-page into closed `<details>`.
- Mozilla, [Bug 1724299: Implement auto-expanding `<details>`](https://bugzilla.mozilla.org/show_bug.cgi?id=1724299).
- [`actions/upload-pages-artifact` v5.0.0, `action.yml`](https://github.com/actions/upload-pages-artifact/blob/fc324d3547104276b827a68afc52ff2a11cc49c9/action.yml): the `tar` exclusions behind §12.
- Measurements: production build of `main` at the PR 24 merge; spike builds in a throwaway worktree (fragments for all 753 files; pages without file HTML).
