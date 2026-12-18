# UX audit: portfolio and pipeline catalogue

|                   |                                                                                                            |
| ----------------- | ---------------------------------------------------------------------------------------------------------- |
| **Scope**         | Every page type of the site, English and French, desktop and mobile, light and dark themes                 |
| **Build audited** | `main` at `b1ef22f` (after the pipeline catalogue was merged)                                              |
| **Date**          | 2026-12-16                                                                                                 |
| **Status**        | All 12 findings fixed, one commit each; re-measured on the final build in [§7](#7-results-after-the-fixes) |
| **Follow-up**     | [Round 2](./ux-audit-round-2.md): the Infrastructure catalogue and long pages on phones                    |

## 1. Why this audit exists

The request, verbatim:

> "lets improve the UX before we jump to the IaC. its not intuitive right now, too much navigation with unclear of where we are in the breadcrumb. thats not all, we need to do a real UX Designer analysis and fix the issues one by one."

The previous request set the bar for what the catalogue is for:

> "add the examples pipelines for DevOps, DevSecOps, MLOps, for various company size with a proper preview and readme section with explanation of everything."

So the catalogue is the product's main asset. A visitor must always know **where they are**, **what else exists next to it**, and **how to get there in one step**. Today the site falls short on all three.

## 2. Method

The audit uses evidence, not taste. Every finding below carries a measurement, a screenshot observation or an automated rule result.

| Technique                | Tooling                                                                                                                                       | What it produced                                                                                                                 |
| ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Heuristic evaluation     | Nielsen's 10 usability heuristics, severity scale 0–4                                                                                         | One heuristic and one severity per finding                                                                                       |
| Guideline review         | GOV.UK Design System, USWDS, W3C ARIA Authoring Practices, WCAG 2.2 Understanding docs (primary texts, quoted in [§3](#3-reference-guidance)) | The expected behaviour for breadcrumbs, in-page navigation and location                                                          |
| Instrumented walkthrough | Playwright + Chromium on the production build, served by `scripts/preview.ts` (GitHub Pages emulation)                                        | Page length in viewports, header behaviour, landmarks, active navigation, small targets, horizontal overflow, per-section height |
| Automated accessibility  | axe-core 4.14.1, rule sets `wcag2a`, `wcag2aa`, `wcag21aa`, `wcag22aa`, `best-practice`, light and dark                                       | Contrast, landmark and heading violations                                                                                        |
| Task analysis            | Counting clicks and screens of scrolling for the journeys in [§4](#4-key-journeys)                                                            | Cost of each journey before and after                                                                                            |

Viewports: desktop 1440 × 900, mobile 390 × 844 (a common modern phone width).

**Not done, and why:** no moderated sessions with real users. This is a heuristic and instrumented audit. The [§8 follow-up](#8-follow-up-not-in-this-change) lists the usability test that should validate it.

## 3. Reference guidance

These are quoted verbatim from the primary sources, which their owners publish on GitHub. nngroup.com and design-system.service.gov.uk could not be reached from the audit environment; the GOV.UK text below comes from the source repository of the same page.

**GOV.UK Design System, Breadcrumbs** (`alphagov/govuk-design-system`, `src/components/breadcrumbs/index.md`)

> "The breadcrumbs component helps users to understand where they are within a website's structure and move between levels."
>
> "Use the breadcrumbs component when you need to help users understand and move between the multiple levels of a website."
>
> "Always place breadcrumbs at the top of a page, before the `<main>` element. Placing them here means that the 'Skip to main content' link allows the user to skip all navigation links, including breadcrumbs."
>
> "If you have long breadcrumbs you can configure the component to only show the first and last items on mobile devices."

**USWDS, Breadcrumb** (`uswds/uswds-site`)

> "Breadcrumbs allow a user to navigate “up” to a parent section instead of “Back” to the previous page."

**USWDS, In-page navigation**

> "In-page navigation helps users understand the contents of a page and navigate to the section they need to read. This component is most suited for lengthy pages. The component is displayed alongside the main content in a sticky container that remains fixed when the user scrolls."
>
> "[It] utilizes the Intersection Observer API which provides a performant, future-proof way of assuring that the navigation highlights the current section visible in the viewport."

**W3C ARIA Authoring Practices, Breadcrumb Pattern** (`w3c/aria-practices`)

> "Breadcrumb trail is contained within a navigation landmark region."
>
> "The landmark region is labelled via aria-label or aria-labelledby."
>
> "The link to the current page has aria-current set to page. If the element representing the current page is not a link, aria-current is optional."

**WCAG 2.2 Understanding documents** (`w3c/wcag`)

| Criterion                      | Quoted goal                                                                                                                          |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------ |
| 2.4.8 Location (AAA)           | "Users know where they are in a set of pages." / "Use breadcrumbs, site maps, or other indicators to give context."                  |
| 2.4.5 Multiple Ways (AA)       | "Provide at least two options for reaching the same content."                                                                        |
| 2.4.11 Focus Not Obscured (AA) | "Typical types of content that can overlap focused items are sticky footers, sticky headers, and non-modal dialogs."                 |
| 2.5.8 Target Size (AA)         | "The requirement is for targets to be at least 24 by 24 CSS pixels in size." (with a spacing exception and an inline-text exception) |

## 4. Key journeys

| #   | Journey                                                                              | Today                                                                                                                                                                       |
| --- | ------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| J1  | From the home page, reach the pipeline catalogue                                     | The home page never mentions the catalogue. The primary button "See the work" goes to **Projects**. The only route is the header link "Pipelines".                          |
| J2  | On _MLOps · Enterprise_, open _DevSecOps · Enterprise_ (same size, other discipline) | "← MLOps" → "← All pipelines" → scroll 1–2 screens → card. **3 clicks + scrolling**, or header "Pipelines" + scroll + card.                                                 |
| J3  | On _MLOps · Enterprise_, compare with _MLOps · Scale-up_                             | The "Previous: Scale-up" link exists but sits at the end of the Overview section. Once you scroll past it, the page is 27 more screens long and there is no way back to it. |
| J4  | Halfway down a pipeline page, find out where you are and jump to _Files_             | Nothing on screen says which pipeline or which section you are in (see screenshot evidence F2). The only table of contents is at the top of the page, **14 screens up**.    |
| J5  | Land on a pipeline page from a search engine or a shared link                        | One back link, "← MLOps". The site's structure (Home › Pipelines › MLOps › Enterprise) is not shown anywhere.                                                               |

## 5. Measurements (before)

### 5.1 Page length, in viewport heights

| Page                              |  Desktop |   Mobile |
| --------------------------------- | -------: | -------: |
| Home                              |      2.2 |      4.5 |
| Pipeline catalogue                |      3.2 |      8.1 |
| Discipline (DevSecOps)            |      2.5 |      4.9 |
| **Pipeline (MLOps · Enterprise)** | **28.8** | **49.6** |
| Pipeline (FR · DevOps · Startup)  |     15.8 |     25.5 |
| Project (DevSecOps pipeline)      |      4.1 |      7.1 |
| Experience                        |      4.7 |      9.6 |

Where the 28.8 desktop screens of _MLOps · Enterprise_ go:

| Section                                      | Height |
| -------------------------------------------- | -----: |
| Header (title, summary)                      |    0.4 |
| Table of contents                            |    0.1 |
| Overview                                     |    1.0 |
| Pipeline graph                               |    1.1 |
| Explanation (README)                         |   17.5 |
| Files (60 listed, then 60 expandable blocks) |    8.1 |

The README is long on purpose: "explanation of everything" was the requirement. The fix is to make that length easy to move around in, not to cut content.

### 5.2 Orientation and navigation signals

| Signal                                            | Result                                                                                                                             |
| ------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| Breadcrumb landmark (`nav` labelled "Breadcrumb") | **Absent on all 11 page types**                                                                                                    |
| Back links                                        | Three different, one-level-only labels: "← All pipelines", "← MLOps", "← All projects"                                             |
| Active item in the header                         | Correct on every page ("Pipelines" stays active on sub-pages)                                                                      |
| Sticky header                                     | Desktop yes (65 px). Mobile no: it is static and 113 px tall because the navigation wraps onto two lines                           |
| In-page table of contents                         | Pipeline pages only, at the top, not sticky, no current-section highlight. The README has a **second**, separate table of contents |
| Unused space beside long content                  | Desktop: the reading column is about 860 px wide; about 410 px to its right stays empty for all 28.8 screens                       |

### 5.3 Automated accessibility (axe-core 4.14.1)

| Rule                                      | Where                                                                                                                                                          | Light theme           | Dark theme |
| ----------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------- | ---------- |
| `color-contrast` (WCAG 1.4.3 AA, serious) | Brand mark `#15803d` on `#e4f0ea` = **4.28:1**. Startup / open-source badges = **4.38:1**. Enterprise badge `#a16207` on `#f6efe6` = **4.31:1**. Needed: 4.5:1 | Every page, 1–9 nodes | Pass       |
| `landmark-unique` (moderate)              | Two `nav` landmarks both labelled "On this page" on pipeline pages; unlabelled `section` on the discipline page                                                | Fail                  | Fail       |
| `heading-order` (moderate)                | Discipline page: card titles are `h3` right after the `h1`, with no `h2` between                                                                               | Fail                  | Fail       |
| `scrollable-region-focusable` (serious)   | A horizontally scrollable code block in a README cannot be reached by keyboard                                                                                 | Fail                  | Fail       |

### 5.4 Mobile layout

| Check                                   | Result                                                                                                                 |
| --------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| Header                                  | Navigation wraps to two lines, with "Contact" alone on the second; the brand name is hidden. 113 px before any content |
| Horizontal page overflow                | **Pipeline page** (the job-graph SVG, 1957 px wide, escapes its scroll box) and discipline page                        |
| Primary call to action on the home page | Projects only; the catalogue is not reachable from the hero                                                            |

## 6. Findings and fix plan

Severity uses Nielsen's scale: **4** usability catastrophe, **3** major, **2** minor, **1** cosmetic.

| ID        | Finding                                                                                                                                                                                                                                                | Heuristic                                                          | Sev.  | Fix                                                                                                                                                                                                                                                                                                                                                                                  | Acceptance criteria                                                                                                                                                  |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------ | :---: | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **UX-1**  | No breadcrumb anywhere; back links go up one level and use three different labels. Users do not know where they are (J5), which is the problem reported.                                                                                               | #1 Visibility of system status; #6 Recognition rather than recall  | **4** | A real breadcrumb on every inner page: `Home › Pipelines › MLOps › Enterprise`. Placed before `<main>` (GOV.UK) inside a `nav` labelled "Breadcrumb", with the current page marked `aria-current="page"` (APG). Built once in the layout from route data, so every page gets it the same way. On mobile, the middle items collapse (GOV.UK pattern). Replaces the ad-hoc back links. | Present on every page except Home; correct in EN and FR; axe clean; one landmark; current page not a link                                                            |
| **UX-2**  | Lateral movement between the 9 pipelines needs 3 clicks and scrolling (J2, J3); the previous/next size links are buried in Overview. "Too much navigation."                                                                                            | #7 Flexibility and efficiency of use; #3 User control and freedom  | **4** | A **catalogue switcher** on every pipeline page: a compact 3 × 3 grid (DevOps / DevSecOps / MLOps × Startup / Scale-up / Enterprise). The current cell is highlighted; every other cell is one click away.                                                                                                                                                                           | Any pipeline reachable from any other in **1 click**; current cell marked `aria-current="page"`; keyboard reachable                                                  |
| **UX-3**  | On a 28.8-screen page there is no sense of position and no way to jump (J4); two separate tables of contents; the right-hand column is empty.                                                                                                          | #1 Visibility of system status; #8 Aesthetic and minimalist design | **4** | A **sticky side rail** on wide screens holding the switcher and **one** merged "On this page" list (Overview, Graph, Explanation with its README sections, Files). The current section is highlighted with Intersection Observer (USWDS). On narrow screens the rail becomes a collapsible "Contents" block at the top.                                                              | Current section highlighted while scrolling; one "On this page" landmark; rail never hides keyboard focus (WCAG 2.4.11); works without JavaScript (links still jump) |
| **UX-4**  | Files are listed twice (60 links, then 60 blocks): 8.1 screens.                                                                                                                                                                                        | #8 Aesthetic and minimalist design                                 |   3   | List each file **once**, grouped by folder (workflows first), each a collapsible block. The folder heading shows the file count.                                                                                                                                                                                                                                                     | Files section height drops by about half; every file still has a stable anchor                                                                                       |
| **UX-5**  | The discipline page repeats the three cards already on the catalogue page. Its one unique asset, the comparison table, sits below them and is reached through the vague link "Controls by company size →".                                             | #4 Consistency and standards; #8 Minimalism                        |   3   | Make the discipline page what its link promises: **"Compare company sizes"**. The comparison table comes first and its column headers link to the three pipelines. Rename the catalogue link to "Compare the 3 sizes". Fix the heading order.                                                                                                                                        | Table above the fold on desktop; heading order valid; one-line link label states the destination                                                                     |
| **UX-6**  | The home page does not surface the catalogue (J1), although it is the main asset.                                                                                                                                                                      | #2 Match between system and the real world; #6 Recognition         |   3   | Primary button "Explore the pipeline catalogue". A short catalogue section on Home with the 3 disciplines and the 3 sizes, each linking in. "See projects" becomes the secondary button.                                                                                                                                                                                             | Catalogue reachable from the home hero in 1 click, EN and FR                                                                                                         |
| **UX-7**  | Mobile header wraps onto two lines (113 px) and hides the brand name.                                                                                                                                                                                  | #8 Minimalism; #4 Consistency                                      |   2   | One row for the brand and the language switch; one row for the 5 links with no wrapping, sized to fit at 360 px and above.                                                                                                                                                                                                                                                           | No wrapped link at 360 px and wider; header ≤ 100 px                                                                                                                 |
| **UX-8**  | Pipeline page scrolls sideways on mobile (graph SVG escapes its box).                                                                                                                                                                                  | #8; WCAG 1.4.10 Reflow                                             |   3   | Fix the layout constraint (`min-width: 0` on the grid item) so the graph scrolls inside its own box.                                                                                                                                                                                                                                                                                 | No horizontal page overflow at 320 px on any page                                                                                                                    |
| **UX-9**  | Light-theme contrast below 4.5:1 on the brand mark and badges.                                                                                                                                                                                         | WCAG 1.4.3 (AA)                                                    |   3   | Darken the light-theme badge and brand-mark text colours; keep the dark theme as is.                                                                                                                                                                                                                                                                                                 | axe `color-contrast` clean on every page, both themes                                                                                                                |
| **UX-10** | Duplicate or unlabelled landmarks; scrollable code not keyboard-reachable.                                                                                                                                                                             | WCAG 1.3.1, 2.1.1                                                  |   2   | Single labelled "On this page"; label the comparison region; make scrollable code blocks focusable (`tabindex="0"` with a label).                                                                                                                                                                                                                                                    | axe clean on all audited pages                                                                                                                                       |
| **UX-11** | After 28 screens the page just ends: no "next" at the bottom.                                                                                                                                                                                          | #3 User control and freedom                                        |   2   | A pager at the end of each pipeline page: previous / next size, and "Back to top".                                                                                                                                                                                                                                                                                                   | Pager present; links correct at the first and last size                                                                                                              |
| **UX-12** | _Found while verifying UX-11._ A document-wide `scroll-behavior: smooth` made React Router's scroll reset animate: every client-side navigation from deep in a page (pager, switcher, breadcrumb) replayed a ~1.5 s scroll from the bottom to the top. | #4 Consistency and standards                                       |   2   | Remove the global rule. In-page jumps become instant; the sticky table of contents shows where they landed.                                                                                                                                                                                                                                                                          | After a client-side navigation from the bottom of a page, `scrollY` is 0 within 300 ms                                                                               |

**Order of work:** UX-1 → UX-2/3 (one layout change) → UX-4 → UX-5 → UX-6 → UX-7 → UX-8 → UX-9 → UX-10 → UX-11 → UX-12. Each fix is its own commit, so each can be reviewed or reverted on its own.

**Explicitly not changed:** content length of the READMEs (required to "explain everything"), URLs (every existing link keeps working), visual identity.

## 7. Results after the fixes

Measured on the final build of this branch with the same scripts, viewports (desktop 1440 × 900, mobile 390 × 844) and axe-core version as [§5](#5-measurements-before).

### 7.1 Journeys

| #   | Journey                                     | Before                                                       | After                                                                                                                           | Fixed by    |
| --- | ------------------------------------------- | ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| J1  | Home → pipeline catalogue                   | Header link only; the hero's primary button went to Projects | **1 click** from the hero's primary button, or from any of the 9 size links in the new home catalogue section                   | UX-6        |
| J2  | MLOps · Enterprise → DevSecOps · Enterprise | 3 clicks + scrolling                                         | **1 click** in the catalogue switcher                                                                                           | UX-2        |
| J3  | MLOps · Enterprise → MLOps · Scale-up       | Link buried in Overview, 27 screens above the page end       | **1 click** in the switcher (any scroll position on desktop), or in the pager at the end of the page                            | UX-2, UX-11 |
| J4  | Mid-page: where am I, jump to Files         | Nothing on screen; table of contents 14 screens up           | Desktop: sticky rail shows the current section and sub-section, **1 click** to Files or to any folder of files. Mobile: see 7.5 | UX-3        |
| J5  | Arrive from a search engine or shared link  | One "← MLOps" back link                                      | Breadcrumb `Home › Pipelines › MLOps › Enterprise` before the content, every level a link                                       | UX-1        |

### 7.2 Page length, in viewport heights

| Page                              | Desktop before | Desktop after | Mobile before | Mobile after | Why it changed                                                                   |
| --------------------------------- | -------------: | ------------: | ------------: | -----------: | -------------------------------------------------------------------------------- |
| Home                              |            2.2 |       **2.7** |           4.5 |      **6.0** | Longer on purpose: the new catalogue section (UX-6)                              |
| Pipeline catalogue                |            3.2 |           3.2 |           8.1 |          8.0 |                                                                                  |
| Discipline (DevSecOps)            |            2.5 |           2.5 |           4.9 |          4.9 | Same length, but the comparison table now comes first (top at 409 px on desktop) |
| **Pipeline (MLOps · Enterprise)** |       **28.8** |      **25.9** |      **49.6** |     **46.7** | Files listed once and collapsed (UX-4)                                           |
| Pipeline (FR · DevOps · Startup)  |           15.8 |      **11.8** |          25.5 |     **20.7** | Same                                                                             |
| Project (DevSecOps pipeline)      |            4.1 |           4.1 |           7.1 |          7.1 |                                                                                  |
| Experience                        |            4.7 |           4.7 |           9.6 |          9.6 |                                                                                  |

Sections of _MLOps · Enterprise_ on desktop:

| Section              |                                     Before |                                         After | Note                                                                                                                                         |
| -------------------- | -----------------------------------------: | --------------------------------------------: | -------------------------------------------------------------------------------------------------------------------------------------------- |
| Header               |                                        0.4 |                                           0.4 |                                                                                                                                              |
| Table of contents    |                                        0.1 |                                             0 | Moved into the sticky rail                                                                                                                   |
| Overview             |                                        1.0 |                                           0.9 | Previous/next line moved to the pager                                                                                                        |
| Pipeline graph       |                                        1.1 |                                           1.1 |                                                                                                                                              |
| Explanation (README) |                                       17.5 |                                      **18.2** | **Cost of the rail:** the reading column is narrower, so the same text wraps onto more lines. The README's own table of contents was removed |
| Files                | 8.1 (60 listed, then 60 expandable blocks) | **4.4** (55 files, once, in 10 folder groups) | 5 of the 60 were stray `.ruff_cache` files; the listing now follows `git ls-files`                                                           |
| Pager                |                                          — |                                           0.2 | New (UX-11)                                                                                                                                  |

The page is still long because the READMEs are the content ("explanation of everything"); the fixes target **orientation and movement within** that length rather than cutting it.

### 7.3 Orientation and navigation signals

| Signal                      | Before                                            | After                                                                                                                                                            |
| --------------------------- | ------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Breadcrumb landmark         | Absent on all 11 page types                       | On every inner page (discipline, pipeline, project), EN and FR; absent on top-level pages, as GOV.UK recommends; current page is text with `aria-current="page"` |
| Back links                  | Three different one-level labels                  | Removed; the breadcrumb replaces them                                                                                                                            |
| Sticky header               | Desktop 65 px; mobile static, **113 px**, 2 lines | Desktop 65 px; mobile static, **89 px**, brand name and every link on one scrollable row with edge fades                                                         |
| In-page table of contents   | Top of page only, no current section, two lists   | **One** list in a sticky rail (desktop), current section and its parent highlighted while scrolling, including at the page bottom                                |
| Unused space beside content | ~410 px empty for 28.8 screens                    | Holds the catalogue switcher and the table of contents                                                                                                           |
| End of a pipeline page      | Nothing                                           | Pager: previous/next size with team size, "Compare the 3 sizes", "Back to top" (moves focus to `main`)                                                           |
| Scroll after navigation     | ~1.5 s animated scroll back to the top (UX-12)    | New page at its top within 300 ms                                                                                                                                |

### 7.4 Automated accessibility and layout

| Check                                                      | Before                                                                              | After                                                                                                                                           |
| ---------------------------------------------------------- | ----------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| axe-core, 14 pages × light and dark (EN and FR)            | `color-contrast`, `landmark-unique`, `heading-order`, `scrollable-region-focusable` | **0 violations**                                                                                                                                |
| Contrast of tinted badges and the brand mark (light)       | 4.28, 4.38, 4.31 : 1                                                                | ≥ 4.5 : 1 through `--accent-on-soft`, `--info-on-soft` and `--warning-on-soft`; dark theme unchanged                                            |
| Horizontal page overflow at **320 px** (WCAG 1.4.10)       | 13 of 20 pages scanned (wider than §5.4 recorded at 390 px)                         | **0 of 20**                                                                                                                                     |
| Targets under 24 px, _MLOps · Enterprise_ desktop / mobile | 134 / 124                                                                           | 57 / 27: almost all inline links inside README prose or the footer, covered by the inline exception of WCAG 2.5.8; rail links are 28–32 px tall |

### 7.5 Known limits, honestly stated

- **Mobile has no sticky "where am I".** Below 64rem the rail sits inline at the top: the full switcher and the four top-level sections as chips (291 px). This differs from the plan's "collapsible Contents block", because the chips already fit in less space than a collapsed block plus its content would. Mid-page orientation on a phone relies on the section headings and the end-of-page pager. A sticky mobile "current section" bar is a candidate for a later round, after the usability test in §8 shows whether it is needed.
- **The rail costs the README 0.7 screens** of extra wrapping on desktop (7.2).
- **No user has tested this yet.** Everything here is heuristic and instrumented; §8 is the next step.

## 8. Follow-up, not in this change

- **Moderated usability test** with 5 participants (Nielsen's rule of thumb for finding most problems in a round), tasks J1–J5, think-aloud, time on task and success rate, before and after.
- **Analytics-free success signal:** none is collected today by design (no trackers). If wanted, a privacy-respecting counter is a separate decision.

## Sources

- GOV.UK Design System, Breadcrumbs: <https://design-system.service.gov.uk/components/breadcrumbs/> (source: <https://github.com/alphagov/govuk-design-system/blob/main/src/components/breadcrumbs/index.md>)
- USWDS, Breadcrumb: <https://designsystem.digital.gov/components/breadcrumb/> (source: <https://github.com/uswds/uswds-site>)
- USWDS, In-page navigation: <https://designsystem.digital.gov/components/in-page-navigation/>
- W3C ARIA Authoring Practices, Breadcrumb Pattern: <https://www.w3.org/WAI/ARIA/apg/patterns/breadcrumb/>
- WCAG 2.2 Understanding: [Location](https://www.w3.org/WAI/WCAG22/Understanding/location.html), [Multiple Ways](https://www.w3.org/WAI/WCAG22/Understanding/multiple-ways.html), [Focus Not Obscured (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html), [Target Size (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html)
- Nielsen Norman Group, 10 Usability Heuristics: <https://www.nngroup.com/articles/ten-usability-heuristics/>; Breadcrumbs: <https://www.nngroup.com/articles/breadcrumbs/> (not reachable from the audit environment; cited by name only)
