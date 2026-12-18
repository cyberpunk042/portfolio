# UX audit, round 2: the infrastructure catalogue and long pages on phones

|                   |                                                                                                                                                                               |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Scope**         | Every page type, with the **Infrastructure** collection that [round 1](./ux-audit.md) predates (9 stacks, 40 of the 76 routes); EN and FR, desktop and mobile, light and dark |
| **Build audited** | `main` at `67d1cf0` (after MLOps · Enterprise infrastructure was merged)                                                                                                      |
| **Date**          | 2026-12-18                                                                                                                                                                    |
| **Status**        | 9 findings; fix plan in [§6](#6-findings-and-fix-plan); results in [§7](#7-results-after-the-fixes)                                                                           |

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
| **UX-16** | No sense of position on phones: stack and pipeline pages are 28–69 screens long, and below 64 rem the "On this page" list sits only at the top. Round 1 deferred this (its §7.5); the infrastructure pages make it worse.                                    | #1 Visibility of system status; WCAG 2.4.8 Location          | **3** | A sticky bar on narrow screens: the current section's name, and a button that opens the page's contents. Same Intersection Observer as the desktop rail. Without JavaScript, the inline contents stay as they are.                                                                                                                                               | Current section visible at any scroll position at 390 px; contents reachable in 1 tap; the bar never hides focus (WCAG 2.4.11); axe clean |
| **UX-17** | Infrastructure summaries are 61–164 words (pipelines 30–71). Each is a stack page's lead and an index card: the first screen of a stack page is a paragraph, and the Infrastructure index is 56 % longer than Pipelines (J10).                               | #8 Aesthetic and minimalist design                           |   2   | Rewrite the 9 infrastructure summaries, EN and FR, to the length of the pipeline ones; the detail is in each README already. A schema rule keeps every summary at most 70 words in English and 90 in French.                                                                                                                                                     | Schema rule enforced by the build; Infrastructure index no longer than the Pipelines index ± 0.5 screen on desktop                        |
| **UX-18** | The two catalogues do not point to each other on their index and discipline pages (J8): 0 links in the content.                                                                                                                                              | #6 Recognition rather than recall; WCAG 2.4.5 Multiple Ways  |   2   | One line under each index and discipline page's introduction: "The infrastructure these pipelines deploy to →" and "The pipelines that use these stacks →", to the matching page.                                                                                                                                                                                | 1 click between the matching index and discipline pages, EN and FR                                                                        |
| **UX-19** | 13 README tables in 11 READMEs have empty header cells (axe best-practice rule `empty-table-header`): 9 key–value tables whose header row is entirely empty (`\| \| \|`), so they have no headers at all, and 4 comparison tables with an empty corner cell. | WCAG 1.3.1 Info and relationships; axe best practice         |   2   | Name those columns in the READMEs. A catalogue test fails on a README table header with an empty cell, so it cannot come back.                                                                                                                                                                                                                                   | axe clean on every page; test in place                                                                                                    |
| **UX-20** | A stack item containing a comma split into two chips (`GKE Standard (private`, `DNS endpoint)`), introduced by the last change.                                                                                                                              | #4 Consistency and standards                                 |   1   | Correct the entry; the schema rejects an item with unbalanced brackets.                                                                                                                                                                                                                                                                                          | Schema rule in place; chip renders whole                                                                                                  |
| **UX-21** | The graph's job-group toggles are 23.8 px tall.                                                                                                                                                                                                              | WCAG 2.5.8 Target Size (AA)                                  |   1   | Minimum height 24 px (2.75 rem with padding, like the rail links).                                                                                                                                                                                                                                                                                               | No `summary` under 24 px                                                                                                                  |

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

To be measured on the final build with the same scripts.

## Sources

- WCAG 2.2 Understanding, Reflow: <https://www.w3.org/WAI/WCAG22/Understanding/reflow.html> (source: <https://github.com/w3c/wcag/blob/main/understanding/21/reflow.html>)
- GOV.UK Design System, Table: <https://design-system.service.gov.uk/components/table/> (source: <https://github.com/alphagov/govuk-design-system/blob/main/src/components/table/index.md>)
- WCAG 2.2 Understanding: [Info and Relationships](https://www.w3.org/WAI/WCAG22/Understanding/info-and-relationships.html), [Location](https://www.w3.org/WAI/WCAG22/Understanding/location.html), [Multiple Ways](https://www.w3.org/WAI/WCAG22/Understanding/multiple-ways.html), [Target Size (Minimum)](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html)
- Round 1's sources: [ux-audit.md, Sources](./ux-audit.md#sources)
