# UX audit, round 2: the infrastructure catalogue and long pages on phones

|                   |                                                                                                                                                                               |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Scope**         | Every page type, with the **Infrastructure** collection that [round 1](./ux-audit.md) predates (9 stacks, 40 of the 76 routes); EN and FR, desktop and mobile, light and dark |
| **Build audited** | `main` at `67d1cf0` (after MLOps · Enterprise infrastructure was merged)                                                                                                      |
| **Date**          | 2026-12-18                                                                                                                                                                    |
| **Status**        | All 9 findings fixed, one commit each; re-measured on the final build in [§7](#7-results-after-the-fixes)                                                                     |

## 1. Why this round

The request, verbatim:

> "lets improve the UX."

[Round 1](./ux-audit.md) fixed orientation and movement in the pipeline catalogue. Since then the site gained a second catalogue, Infrastructure, whose pages reuse round 1's components but carry different content: longer summaries, a resource inventory with Terraform type names, and READMEs that are longer and more tabular. None of it had been audited. This round applies the same method to the whole site as it is now, and checks that round 1's results still hold.

## 2. Method

Same as [round 1 §2](./ux-audit.md#2-method): Nielsen's heuristics with severities 0–4, primary guideline texts, an instrumented walkthrough with Playwright and Chromium on the production build served by `scripts/preview.ts`, axe-core 4.14.1 (`wcag2a`, `wcag2aa`, `wcag21aa`, `wcag22aa`, `best-practice`) in light and dark, and journey task analysis. Viewports: desktop 1440 × 900, mobile 390 × 844, and 320 px for reflow.

- **Pages:** 16 page types × 2 viewports × 2 themes; every stack page at 320 px.
- **Audit browser only:** the site's Content Security Policy blocks injecting axe, so the audit browser runs with Playwright's `bypassCSP`. The site and its policy are unchanged.
- **Not done:** moderated sessions with users. That is still [round 1 §8](./ux-audit.md#8-follow-up-not-in-this-change).

## 3. Reference guidance

Quoted from the primary sources' repositories, as in round 1.

**WCAG 2.2 Understanding, Reflow (1.4.10, AA)** (`w3c/wcag`, `understanding/21/reflow.html`)

> "A section of content that requires two-dimensional layout for understanding or functionality, such as a table or map, has an exception to this success criterion. However, sections of content within the two-dimensional layout, such as each cell within a table, would still need to meet this success criterion."
>
> "Pass: Tabular data has a Reflow exception. An element that contains a table with a minimum height, width or both, can be styled to provide bidirectional scrollbars allowing a user to scroll the table's content and mitigating bidirectional scrollbars appearing at the page level."
>
> "Whenever possible it is in the best interest of the user to limit two-dimensional scrolling only to the individual sections of content which necessitate such scrolling, rather than allowing the page at large to scroll in two dimensions."

**GOV.UK Design System, Table** (`alphagov/govuk-design-system`, `src/components/table/index.md`)

> "If possible, you should aim to have less data in your tables. If you have a lot of data, try to organise it into multiple tables or multiple pages."
>
> "If you cannot split your data, you can use the CSS class `govuk-table--small-text-until-tablet`. This class reduces the size of the text on small screens so large amounts of data has more empty space around it."

Round 1's references still apply: breadcrumbs (GOV.UK, USWDS, APG), in-page navigation (USWDS), and WCAG 2.4.5 Multiple Ways, 2.4.8 Location, 2.4.11 Focus Not Obscured and 2.5.8 Target Size.

**Design choice drawn from these:** README tables keep their table layout, in their own scroll box, with readable column widths and smaller text on phones. Re-styling rows as stacked cards was rejected: changing a table's `display` removes its semantics in some browser and screen reader combinations, and the quoted guidance does not ask for it.

## 4. Key journeys

| #   | Journey                                                                                 | Today                                                                                                                                                                        |
| --- | --------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| J6  | On a pipeline page, open the infrastructure it deploys to, and come back                | **1 click** each way ("The infrastructure it deploys to →" and the Overview's Pipeline link, both 1.1 screens down). Works.                                                  |
| J7  | Follow a cross-reference inside a README ("see pipeline §4", "`policy/terraform.rego`") | **Leaves the site** for a raw README or file on GitHub, in English, without the rail, breadcrumb or locale, even though this site renders that page or that file             |
| J8  | From the Pipelines index, find where those pipelines run                                | Nothing in the page links to Infrastructure (0 links); only the header does. The same holds in the other direction, and on the discipline pages                              |
| J9  | Read a stack's security model on a phone                                                | Three-column tables squeeze the last column to one or two words per line; the page scrolls sideways; nothing says which section you are in, 30 screens down a 69-screen page |
| J10 | Land on a stack page: what is this?                                                     | The first screen is a 12-line paragraph (164 words) on desktop, 2.5 screens of it on a phone                                                                                 |

## 5. Measurements (before)

### 5.1 Page length, in viewport heights

| Page                               |  Desktop |   Mobile | Note                                                                  |
| ---------------------------------- | -------: | -------: | --------------------------------------------------------------------- |
| Home                               |      3.3 |      7.5 | Round 1: 2.7 / 6.0, longer since the Infrastructure section was added |
| Pipelines index                    |      3.2 |      8.0 | Unchanged since round 1                                               |
| **Infrastructure index**           |  **5.0** | **12.4** | 56 % longer than the Pipelines index on desktop for the same 9 cards  |
| Infrastructure discipline (MLOps)  |      4.2 |      8.9 | Pipeline discipline page: 2.6 / 5.6                                   |
| Pipeline (MLOps · Enterprise)      |     26.2 |     45.3 |                                                                       |
| **Stack (MLOps · Enterprise)**     | **39.1** | **69.3** | Explanation 25.1 / 47.2; Files 8.0 / 11.2                             |
| Stack (DevOps · Startup)           |     16.3 |     28.1 |                                                                       |
| Stack, FR (DevSecOps · Enterprise) |     38.4 |     65.7 |                                                                       |

### 5.2 Accessibility and layout

| Check                                                    | Result                                                                                                                                                                           |
| -------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| axe-core, 16 page types × light and dark × 2 viewports   | `empty-table-header` (best practice) on every stack page sampled (1–2 nodes each); everything else 0. A source scan finds 13 such tables in 11 READMEs, one of them a pipeline's |
| Horizontal page overflow at **320 px**                   | **9 of 18** pages: every stack page, by 92–123 px. Round 1 had brought this to 0 of 20                                                                                           |
| Horizontal page overflow at 390 px                       | Stack pages by 22–53 px. Cause: Terraform type names in the resource inventory (`aws_s3_bucket_server_side_encryption_configuration`, 385 px), which have no break opportunity   |
| Narrowest table column on a phone (stack security model) | One or two words per line; the table also scrolls sideways inside its box                                                                                                        |
| Targets under 24 px                                      | The graph's job-group toggles ("6 jobs"): 342 × **23.8** px, on pipeline and stack pages                                                                                         |
| Breadcrumb, landmarks, one `h1`                          | Correct on every page; labels translated in FR                                                                                                                                   |
| Catalogue switcher cells                                 | Each has an accessible name and a title ("DevOps, Startup"): not a finding                                                                                                       |

### 5.3 Content signals

| Signal                                                       | Pipelines          | Infrastructure                                |
| ------------------------------------------------------------ | ------------------ | --------------------------------------------- |
| Summary length (EN), shown as each page's lead and each card | 30–71 words        | **61–164 words**                              |
| README links to another catalogue page                       | 38, all to GitHub  | 42, all to GitHub                             |
| README links to the example's own files                      | 151, all to GitHub | 256, all to GitHub                            |
| Stack list items broken by a comma                           | 0                  | 1 (`GKE Standard (private` / `DNS endpoint)`) |

## 6. Findings and fix plan

| ID        | Finding                                                                                                                                                                                                                                                      | Heuristic / criterion                                        | Sev.  | Fix                                                                                                                                                                                                                                                                                                                                                              | Acceptance criteria                                                                                                                       |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------ | :---: | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| **UX-13** | Every stack page scrolls sideways on phones (9 of 18 pages at 320 px): Terraform type names in the resource inventory cannot wrap. A regression of round 1's UX-8.                                                                                           | WCAG 1.4.10 Reflow (AA)                                      | **3** | Offer a line break after each `_` in type names (`<wbr>`), so a name wraps at a word boundary and never mid-word.                                                                                                                                                                                                                                                | 0 pages with horizontal overflow at 320 px, all 76 routes                                                                                 |
| **UX-14** | On phones, README tables squeeze columns to one or two words per line (J9). They are the main reason a stack page is 69 screens long.                                                                                                                        | WCAG 1.4.10 (cells must reflow); #8 Aesthetic and minimalist | **3** | Below tablet width, table text is smaller (GOV.UK) and each column keeps a readable minimum width; the table scrolls inside its own box, which already exists and is keyboard-focusable.                                                                                                                                                                         | No table cell narrower than its minimum at 390 px; stack page mobile length reduced, measured                                             |
| **UX-15** | README links to other catalogue pages (80) and to the example's own files (407) all leave the site for GitHub (J7), losing the rail, breadcrumb and language, while the site renders that very page or file.                                                 | #4 Consistency and standards; #3 User control and freedom    | **3** | Resolve them at build time: a link to another catalogue README goes to its page here, keeping the section anchor and the reader's language; a link to one of the example's files goes to that file in the page's Files section, opened. Only files the page does not render stay on GitHub. A test fails the build on a link to a missing page, section or file. | 0 README links to GitHub for content the site renders; every internal link and anchor resolves (test)                                     |
| **UX-16** | No sense of position on phones: stack and pipeline pages are 28–69 screens long, and below 64 rem the "On this page" list sits only at the top. Round 1 deferred this (its §7.5); the infrastructure pages make it worse.                                    | #1 Visibility of system status; WCAG 2.4.8 Location          | **3** | A sticky bar on narrow screens: the current section's name, and a button that opens the page's contents. Same scroll-spy as the desktop rail. Without JavaScript, the inline contents stay as they are.                                                                                                                                                          | Current section visible at any scroll position at 390 px; contents reachable in 1 tap; the bar never hides focus (WCAG 2.4.11); axe clean |
| **UX-17** | Infrastructure summaries are 61–164 words (pipelines 30–71). Each is a stack page's lead and an index card: the first screen of a stack page is a paragraph, and the Infrastructure index is 56 % longer than Pipelines (J10).                               | #8 Aesthetic and minimalist design                           |   2   | Rewrite the 9 infrastructure summaries, EN and FR, to the length of the pipeline ones; the detail is in each README already. A schema rule keeps every summary at most 70 words in English and 90 in French.                                                                                                                                                     | Schema rule enforced by the build; Infrastructure index no longer than the Pipelines index ± 0.5 screen on desktop                        |
| **UX-18** | The two catalogues do not point to each other on their index and discipline pages (J8): 0 links in the content.                                                                                                                                              | #6 Recognition rather than recall; WCAG 2.4.5 Multiple Ways  |   2   | One line under each index and discipline page's introduction: "The infrastructure these pipelines deploy to →" and "The pipelines that use these stacks →", to the matching page.                                                                                                                                                                                | 1 click between the matching index and discipline pages, EN and FR                                                                        |
| **UX-19** | 13 README tables in 11 READMEs have empty header cells (axe best-practice rule `empty-table-header`): 9 key–value tables whose header row is entirely empty (`\| \| \|`), so they have no headers at all, and 4 comparison tables with an empty corner cell. | WCAG 1.3.1 Info and relationships; axe best practice         |   2   | Name those columns in the READMEs. A catalogue test fails on a README table header with an empty cell, so it cannot come back.                                                                                                                                                                                                                                   | axe clean on every page; test in place                                                                                                    |
| **UX-20** | A stack item containing a comma split into two chips (`GKE Standard (private`, `DNS endpoint)`), introduced by the last change.                                                                                                                              | #4 Consistency and standards                                 |   1   | Correct the entry; the schema rejects an item with unbalanced brackets.                                                                                                                                                                                                                                                                                          | Schema rule in place; chip renders whole                                                                                                  |
| **UX-21** | The graph's job-group toggles are 23.8 px tall.                                                                                                                                                                                                              | WCAG 2.5.8 Target Size (AA)                                  |   1   | Minimum height 1.5 rem (24 px).                                                                                                                                                                                                                                                                                                                                  | No `summary` under 24 px                                                                                                                  |

**Order of work:**

1. UX-13 and UX-14, the mobile layout (CSS and one component).
2. UX-15, the links.
3. UX-16, the mobile position bar.
4. UX-17, the summaries.
5. UX-18, UX-19, UX-20 and UX-21.

Each fix is its own commit.

**Explicitly not changed:**

- README length.
- URLs.
- Visual identity.
- The desktop rail, which round 1 tested.

**Observed, not a UX finding:** on the first build after the environment restarted, the prerender's first request timed out while the whole catalogue loaded cold. The next two builds took 9 s each, and CI passes. It is recorded here because a slow cold start is what a first-time contributor would hit.

## 7. Results after the fixes

Measured on the final build of the branch with the same scripts, viewports and axe version as §5. Commits, in order: `4899d24` (UX-13), `c6e8535` (UX-14), `a3f40b3` (UX-15), `4e2319c` (UX-16), `9104533` (UX-17), `f24ba73` (UX-18), `699bc98` (UX-19), `7518c73` (UX-20), `2f1ca6b` (UX-21).

### 7.1 Findings

| ID    | Result                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| UX-13 | A `<wbr>` after each underscore of a Terraform type name. **0 of 76** routes overflow at 320 px (was 9 of 18 sampled); 0 overflow at 390 px. Copied text is unchanged. Unit test on the split.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| UX-14 | Below 40 rem, README tables use 0.85 rem text and a 8.5 rem minimum column width. At 390 px, cells narrower than 120 px: **46 → 0** (MLOps · Enterprise stack), 14 → 0 (DevOps · Startup stack), 64 → 0 (MLOps · Enterprise pipeline). Wider tables scroll inside their focusable box, which data tables may do under 1.4.10.                                                                                                                                                                                                                                                                                                                                                                                                                    |
| UX-15 | README links resolve at build time. On the 18 catalogue pages: **407** go to the page's own Files entries (a top-level folder to its heading, a file to its entry, which opens on arrival), **82** to another catalogue page in the reader's locale and section, **37** to sections of the same README, and **0** to GitHub for anything the site shows (was 487). 2 links to design docs stay on GitHub. Links into the site use the router. Heading ids now follow GitHub's algorithm, which fixed 3 anchors that did not exist on the site. A README link to a missing file fails the build; a test checks that every link into the site lands on an element of its target page in both locales, and it was checked to catch a broken anchor. |
| UX-16 | Below 64 rem, a bar under the header names the current section and opens the full contents in a popover. At 390 and 800 px: headings reached from it land below the bar; 60 elements tabbed backwards stay at least 51 px clear of it (WCAG 2.4.11); Escape and an outside tap close the panel; Chromium exposes `expanded` false/true on the button. Hidden at 1280 px, where the rail is sticky. axe clean with the bar shown and with the panel open, light and dark.                                                                                                                                                                                                                                                                         |
| UX-17 | The eight summaries over the limit rewritten in EN and FR: English **60–70 words** (was 61–164), French 71–84. The schema rejects a card summary over 70 words in English or 90 in French; a test covers it.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| UX-18 | One line under the introduction of the two index pages and the six discipline pages leads to the matching page of the other catalogue. Checked on 6 pages, EN and FR: 1 click, right page and locale.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| UX-19 | 13 header rows named ("Aspect · Detail", "Field · Value", "Setting"). axe `empty-table-header`: **0**. A test fails on any empty header cell in any README; it was checked to catch a revert.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| UX-20 | The entry is quoted, so it renders as one chip. The schema rejects a stack item with unbalanced brackets; a test reproduces the YAML split.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| UX-21 | The graph's job-list toggle and the README "Diagram source (Mermaid)" toggle, which the site-wide check found at the same 23.8 px, now have a 1.5 rem minimum. All 76 routes at 1280 and 390 px: **3,432** visible `<summary>` toggles, **0** under 24 px.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |

### 7.2 Page length, in viewport heights

| Page                               | Desktop before → after | Mobile before → after |
| ---------------------------------- | ---------------------: | --------------------: |
| Home                               |              3.3 → 3.3 |             7.5 → 7.5 |
| Pipelines index                    |              3.2 → 3.2 |             8.0 → 8.1 |
| **Infrastructure index**           |          **5.0 → 3.9** |       **12.4 → 10.4** |
| Infrastructure index, FR           |              5.2 → 4.0 |           13.3 → 11.2 |
| Infrastructure discipline (MLOps)  |              4.2 → 3.6 |             8.9 → 8.0 |
| Pipeline (MLOps · Enterprise)      |            26.2 → 26.2 |           45.3 → 41.6 |
| **Stack (MLOps · Enterprise)**     |        **39.1 → 38.8** |       **69.3 → 63.5** |
| Stack (DevOps · Startup)           |            16.3 → 16.3 |           28.1 → 25.7 |
| Stack, FR (DevSecOps · Enterprise) |            38.4 → 38.2 |           65.7 → 60.8 |

The Pipelines index gains 0.1 screen on mobile for its new cross-link line. On a phone, a stack page is still 26–64 screens: README length was explicitly out of scope (§6). What changed is that the reader now always sees where they are (UX-16) and reads tables a phrase per line (UX-14).

### 7.3 Accessibility and layout

| Check                                                  | Before                    | After                                    |
| ------------------------------------------------------ | ------------------------- | ---------------------------------------- |
| axe-core, 16 page types × light and dark × 2 viewports | 12 of 64 with a violation | **0 of 64**                              |
| axe-core with the section bar shown and its panel open | n/a                       | **0** (2 pages × light and dark)         |
| Horizontal overflow at 320 px                          | 9 of 18 sampled pages     | **0 of 76** routes                       |
| Horizontal overflow at 390 px                          | 22–53 px on stack pages   | **0**                                    |
| Targets under 24 px (measure script)                   | graph toggles at 23.8 px  | **0** on every page type, both viewports |
| Breadcrumb, landmarks, one `h1`                        | Correct                   | Unchanged                                |

### 7.4 Journeys

| #   | Before                                                        | After                                                                                                         |
| --- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| J6  | 1 click each way                                              | Unchanged                                                                                                     |
| J7  | Leaves the site for GitHub, in English, without the site's UI | Stays on the site, in the reader's locale, at the cited section or file, with the file opened; 1 click        |
| J8  | 0 links between the catalogues' index and discipline pages    | 1 click, from every index and discipline page                                                                 |
| J9  | 1–2 words per line, the page scrolls sideways, no position    | A phrase per cell line, the table scrolls in its own box, the page does not; the current section always shown |
| J10 | 164 words: 12 lines on desktop, 2.5 screens on a phone        | 70 words: 5 lines on desktop (0.18 screen), 14 lines on a phone (0.53 screen)                                 |

### 7.5 Verification

- `npm run verify` (format, types, lint, 55 unit tests, build, build checks) and `scripts/lint-catalog.sh` (18 examples) pass on the final commit.
- The new tests were each checked to fail on the defect they guard: a wrong file anchor (UX-15), a reverted table header (UX-19).
- Checked in Chromium only. Firefox and Safari support everything used (`popover` is Baseline since April 2024, `:has()` since December 2023) but were not run.

## Sources

- WCAG 2.2 Understanding, Reflow: <https://www.w3.org/WAI/WCAG22/Understanding/reflow.html> (source: <https://github.com/w3c/wcag/blob/main/understanding/21/reflow.html>)
- GOV.UK Design System, Table: <https://design-system.service.gov.uk/components/table/> (source: <https://github.com/alphagov/govuk-design-system/blob/main/src/components/table/index.md>)
- WCAG 2.2 Understanding: [Info and Relationships](https://www.w3.org/WAI/WCAG22/Understanding/info-and-relationships.html), [Location](https://www.w3.org/WAI/WCAG22/Understanding/location.html), [Multiple Ways](https://www.w3.org/WAI/WCAG22/Understanding/multiple-ways.html), [Target Size (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html)
- MDN, Using the Popover API (invoker's implicit `aria-expanded`, Baseline April 2024): <https://developer.mozilla.org/en-US/docs/Web/API/Popover_API/Using>
- github-slugger (GitHub's heading anchors, matched by the README renderer): <https://github.com/Flet/github-slugger>
- WCAG 2.2 Understanding, Focus Not Obscured (Minimum): <https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html>
- Round 1's sources: [ux-audit.md, Sources](./ux-audit.md#sources)
