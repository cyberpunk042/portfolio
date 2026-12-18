# Catalogue file delivery: design

|               |                                                                                                                                       |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| **Scope**     | How the **Files** section of the 18 catalogue pages (9 pipelines, 9 infrastructure stacks) gets each file's highlighted code to the reader |
| **Builds on** | [`iac-design.md`](./iac-design.md) §8 (site), [`docs/ux/`](../ux) (UX-4 file groups, UX-15 README links to files)                      |
| **Date**      | 2026-12-18                                                                                                                            |
| **Status**    | Proposed. Nothing in this document is implemented yet                                                                                 |

## 1. Goal

> "what else can we improve now ?"
>
> "do what is best"

A browser sweep of all 76 routes found no errors (the one defect it found, a duplicate anchor, is fixed separately). The largest remaining problem is **page weight**: every catalogue page sends the highlighted code of every file **twice**. The Enterprise infrastructure pages are about 2.4 MB of HTML with about 25,000 elements. This document measures the problem, compares the options, and recommends one. Implementation waits for approval.

## 2. How files reach the reader today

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
- **URL:** `/portfolio/catalog-files/<collection>/<discipline>/<tier>/<path>.html`, for example `/portfolio/catalog-files/infrastructure/mlops/enterprise/bootstrap/main.tf.html`.
- **Locale-independent:** code is the same in English and French, so there is one copy, not two.
- **How it is built:** a React Router resource route (`catalog-files/*`, a loader with no component) that returns `new Response(html, { headers: { "Content-Type": "text/html; charset=utf-8" } })`, with every fragment path in the prerender list. React Router writes prerendered resource routes as static files.
  - **Spike result:** all 753 fragments prerendered; the whole build took about 11 s.

### 6.2 One source of truth for the file list

The prerender list must contain exactly the files the catalogue shows.
- `listFiles` (the `git ls-files` call in `catalog.server.ts`) moves to a plain-Node module, loadable by the build config the same way `routes.manifest.ts` is.
- Both the catalogue loader and the prerender list call it. No second, hand-kept list.
- `verify-build` checks both directions: each file entry on a page has a fragment, and each fragment belongs to an entry.

### 6.3 Loader data

`files` keeps `path`, `language` and `lines`, plus a `fragment` URL. It no longer carries `html`.

### 6.4 The Files section

| Moment | Behaviour |
| --- | --- |
| Page load | Each file is a closed `<details>` with its summary (path, language, line count), exactly as today |
| The reader opens a file | On the first `toggle` to open, fetch the fragment once and keep it in component state; later opens reuse it |
| While loading | The panel shows "Loading…" with `aria-busy="true"`, so screen readers announce it |
| The request fails | A short message and a link to the file on GitHub (`sourceUrl` + path), which works whatever the cause |
| Deep link `#file-…` or README link (C3, C4) | `useOpenTargetedFile` already opens the targeted `<details>`; that open triggers the same fetch. The summary does not move when the code arrives, because the code appears below it |
| Switcher (C6) | Unchanged: anchors and group ids stay in the page |

### 6.5 Without JavaScript (C7)

The `<details>` still opens. Instead of code, it holds a link: "Open this file on GitHub". The README, the inventory, the graphs and the file list stay fully readable. Search engines index the explanations; the code itself is on GitHub. This is an explicit trade-off: today the code is readable on the site without JavaScript; after the change, it is one click away on GitHub.

### 6.6 Security (C2)

- **Same trust as today.** The fragment is inserted with `innerHTML`, as `dangerouslySetInnerHTML` does now. Its content is the same build-time output of the same highlighter, which escapes the source text.
- **Same origin.** The fetch goes to the site's own origin, which `connect-src 'self'` already allows; the policy does not change.
- **Scripts still blocked.** Any script in a fragment would be blocked by the page's CSP, and `verify-build` will also fail the build if a fragment contains `<script`, `on…=` handlers or `javascript:` URLs.
- **Fragments are not documents.** The CSP step (`applyContentSecurityPolicy`) currently treats every `.html` file as a page, and the spike showed it fails on fragments because they have no `<head>`. It will skip `catalog-files/` explicitly, with a comment that says why. The policy that applies is the one of the page that inserts the fragment.

### 6.7 Build output

- React Router writes a `.data` twin for each prerendered resource route. The spike measured 753 files and 7.7 MB of output nothing uses. `buildEnd` deletes them, and `verify-build` checks that none remain.
- Fragments are not listed in `sitemap.xml`: they are parts of pages, not pages.

### 6.8 Guards

| Guard | Where | What fails the build or the test |
| --- | --- | --- |
| Page budget | `verify-build` | Any page's HTML above **400 KB**, or its `.data` above **150 KB** (today's worst after the change: 281 KB and 95 KB, so there is headroom without hiding regressions) |
| Fragment coverage | `verify-build` | A file entry without a fragment, a fragment without an entry, or a leftover `.data` twin |
| Fragment content | `verify-build` | A fragment that contains a script, an event handler attribute or a `javascript:` URL |
| Opening a file | Playwright | Opening a file shows its code; a second open makes no new request |
| Deep link | Playwright | `/…#file-…` opens that file and shows its code |
| README link | Playwright | Clicking a README link to a file opens it with its code |
| Failure path | Playwright | A blocked fragment request shows the GitHub link |

### 6.9 Caching

- GitHub Pages serves files with a short cache lifetime (about 10 minutes, to be confirmed on the deployed site). Fragment URLs are not content-hashed.
- So right after a deploy, a reader whose page is still open could open a file and receive the new version of its code. The worst case is code newer than the page's line count, for at most one cache lifetime.
- Content-hashed fragment names would remove this, but they would put a hash map back into the loader data. Not worth it for this case.

## 7. Expected result

These figures are measured on a spike build without file HTML in the pages, not projected:

| | Today | After | Change |
| --- | ---: | ---: | ---: |
| infrastructure/mlops/enterprise: HTML | 2,421 KB (243 KB gz) | 265 KB (57 KB gz) | −89 % |
| infrastructure/mlops/enterprise: `.data` | 928 KB (112 KB gz) | 91 KB (26 KB gz) | −90 % |
| infrastructure/mlops/enterprise: elements | 24,964 | 3,348 | −87 % |
| infrastructure/devops/enterprise: HTML | 2,374 KB | 281 KB | −88 % |
| pipelines/mlops/enterprise: HTML | 1,885 KB | 174 KB | −91 % |
| infrastructure/devops/startup: HTML | 451 KB | 119 KB | −74 % |
| Site build (pages) | 51 MB | 9.8 MB | −81 % |
| Fragments (one copy for both locales) | none | about 8.3 MB raw, served gzip by Pages | |

Opening a file costs one request: about 11 KB raw on average (a few KB gzip). The largest is `uv.lock` in the MLOps Enterprise pipeline, at 361 KB raw.

## 8. Trade-offs accepted

1. **Find-in-page into closed files.** Chrome [expands closed `<details>` for find-in-page](https://groups.google.com/a/chromium.org/g/blink-dev/c/a6iO__pqI_E), so today Ctrl+F finds text inside files that are not open. After the change it finds only files the reader has opened. Support in [Firefox](https://bugzilla.mozilla.org/show_bug.cgi?id=1724299) and Safari is not confirmed, so for many readers nothing changes. File paths, the README and the inventory stay searchable. If this turns out to matter, a later "Load all files in this folder" control is the remedy, not a reason to keep 25,000 elements.
2. **Code without JavaScript** is on GitHub, not on the site (§6.5).
3. **About 750 static fragments** are added to the build. They are generated, checked both ways by `verify-build`, and never edited by hand.

## 9. Out of scope

- **The remaining element count.** Even after the change, the largest pages keep about 3,300 elements (README, inventory tables, contents list), still above Lighthouse's 1,400. Reducing it means shortening or folding README sections on small screens, which is the separate "long pages on phones" item from round 2 of the UX audit.
- Rewriting the highlighter or changing its output.

## 10. Implementation plan

Each step leaves `npm run verify` and the Playwright suite green.

1. Move `listFiles` to a plain-Node module used by the catalogue loader. No behaviour change.
2. Add the `catalog-files/*` resource route and the fragment prerender list; delete `.data` twins in `buildEnd`; make the CSP step skip fragments; add the coverage and content checks to `verify-build`.
3. Drop `html` from the loader data. Fetch on open in `FilesSection`, with the loading, failure and no-JS states.
4. Add the Playwright tests of §6.8 and the page budget.
5. Re-measure §3 and §7 on the real build, and update this document's status and figures.

## 11. Risks

| Risk | Mitigation |
| --- | --- |
| A file is listed on a page but has no fragment | The `verify-build` coverage check, both directions |
| A slow network makes opening a file feel laggy | Fragments are small; there is a loading state. Prefetching on hover or focus can be added if testing shows a need |
| React Router changes how resource routes are prerendered | The coverage check fails the build. The route uses documented APIs only (`loader`, `prerender`) |
| A fragment fetch error stays silent | The failure state is visible and tested |

## Sources

- React Router, [Pre-rendering](https://github.com/remix-run/react-router/blob/main/docs/how-to/pre-rendering.md): `ssr: false` with `prerender`, the `.data` files, and loaders on prerendered routes. Resource-route prerendering was confirmed by the spike in §6.1 (`Prerender (resource)` in the build log).
- Chrome for Developers, [Avoid an excessive DOM size](https://developer.chrome.com/docs/lighthouse/performance/dom-size): warning above about 800 elements, error above about 1,400.
- Chromium, [Intent to Ship: Auto-expand details elements](https://groups.google.com/a/chromium.org/g/blink-dev/c/a6iO__pqI_E): find-in-page into closed `<details>`.
- Mozilla, [Bug 1724299: Implement auto-expanding `<details>`](https://bugzilla.mozilla.org/show_bug.cgi?id=1724299).
- Measurements: production build of `main` at the PR 24 merge; spike builds in a throwaway worktree (fragments for all 753 files; pages without file HTML).
