# Content clarity audit: what, why and how, for anyone

|                   |                                                                                                                                                |
| ----------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| **Scope**         | The 18 example READMEs (9 pipelines, 9 infrastructure stacks), their catalogue summaries, and the site copy around them                        |
| **Build audited** | `main` at `977f137`                                                                                                                            |
| **Date**          | 2026-12-18                                                                                                                                     |
| **Status**        | Standard defined (§5); piloted on DevOps · Startup (§6); rolled out to all 18 READMEs and the site copy (§7); results and the guard test in §8 |

## 1. Why this audit

The request, verbatim:

> "We have to make sure that everything written make sense everywhere and that its clear for anyone the what,why,how. I have dificulty understanding my own examples"

The examples are technically careful: every control is justified and every claim is sourced. But they are written for someone who already knows the tools. The person who wrote them could not follow them easily. That is the clearest possible signal that a newcomer cannot.

## 2. Method

1. **Read as a newcomer.** The simplest example (DevOps · Startup pipeline) and the hardest (MLOps · Enterprise infrastructure) were read top to bottom. At each point the question was: does the reader know what this is, why it is here, and what happens next?
2. **Measure** all 18 READMEs with a script (§4). Fenced code is excluded. Each line, list item and table-free paragraph is a unit, and units are split into sentences. Acronyms count as undefined when the text never spells them out in brackets; common web terms (HTTP, URL, YAML, JSON, API, SHA, README) are accepted as known.
3. **Compare against a documentation framework** (§3) to name the structural problem rather than only list symptoms.
4. **Pilot** the fix on one README, measure it, and have it reviewed before rolling it out.

**A correction, made during this audit.** A first version of the script joined bullet lists into single sentences. It reported an average sentence of 21.7 words and 25 % of sentences over 25 words. Counting each list item on its own gives 11.9 words and 3 %. Sentence length is therefore not the problem; the earlier figure was an artefact of the measurement.

## 3. Reference guidance

**Diátaxis** (Daniele Procida; adopted by Canonical for Ubuntu's documentation), quoted from its source repository, `evildmp/diataxis-documentation-framework`:

> "Reference guides are **technical descriptions** of the machinery and how to operate it. Reference material is **information-oriented**." (`source/reference.rst`)

> "Explanation deepens and broadens the reader's understanding of a subject. It brings clarity, light and context." (`source/explanation.rst`)

> "Quite often explanation is not explicitly recognised in documentation; and the idea that things need to be explained is often only faintly expressed. Instead, explanation tends to be scattered in small parcels in other sections." (`source/explanation.rst`)

> "**How-to guides must be written from the perspective of the user, not of the machinery.**" (`source/how-to-guides.rst`)

The READMEs match the third quotation exactly. They are excellent reference: walkthroughs, security tables, file lists. But the explanation a newcomer needs first (what problem, what idea, what happens in what order) is scattered in small parcels: a "Why" column here, a bullet there.

**Not used, and why:** Google's developer documentation style guide and GOV.UK's style guide could not be read at the source from this environment (their sites are outside its network). A secondary summary of GOV.UK's 25-word sentence guidance was found, but it comes from a 2014 blog post marked as possibly outdated, so it is not relied on. In any case sentence length turned out not to be the problem (§2).

## 4. Findings

### 4.1 Measured (all 18 READMEs, `main` at `977f137`)

| Measure                                                                         | Result                                                          |
| ------------------------------------------------------------------------------- | --------------------------------------------------------------- |
| Opens by saying **what** it is, **why** it exists and **how** it works, plainly | **0 of 18**                                                     |
| Glossary of the terms used                                                      | **0 of 18**                                                     |
| Acronyms never spelled out, per README                                          | **14** on average; 29 in the two DevSecOps · Enterprise READMEs |
| Average sentence length                                                         | 11.9 words; 3 % over 25 words; 6 units over 40 words in all     |

### 4.2 Read

| ID  | Finding                                                                                                                                                                                                                                                                | Example                                                                                                                                       |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| C-1 | **No plain "what" at the top.** Each README opens with components (accounts, clusters, runner groups) or a slogan. None says, in everyday words, what the example does and for whom.                                                                                   | MLOps · Enterprise infrastructure opens: "four Google Cloud projects, one per trust boundary", then lists KMS, DVC, MLflow, GKE, KServe, ARC. |
| C-2 | **The "why" is a side column.** Reasons exist, but in "Why" cells next to each step. The overall problem the example solves, the situation without it, is never stated.                                                                                                | "Dark launch + traffic shift" is justified, but nothing says first why deploying by hand is a problem.                                        |
| C-3 | **The "how" starts at the machinery.** The first diagram is a job graph (`verify → image → deploy`). The plain sequence of what happens to a change, in order, is never told.                                                                                          | "Pipeline at a glance" is a Mermaid graph plus an event matrix.                                                                               |
| C-4 | **Terms are used before they are defined, or never defined.** Besides acronyms (OIDC, CMEK, SARIF, DVC, CRD, ARC), plain-looking words carry a precise meaning that is never given: _digest_, _revision_, _attribute condition_, _trust boundary_, _ephemeral runner_. | "what leaves the job is the **digest**", with no definition of a digest.                                                                      |
| C-5 | **No reading path.** The pages run 26 to 64 phone screens. Nothing tells a reader which sections answer their question.                                                                                                                                                |                                                                                                                                               |
| C-6 | **Inaccurate shorthand.** Compression to keep sentences short sometimes made them wrong.                                                                                                                                                                               | The DevOps · Startup summary said the new version is tested "on a private URL". The candidate's address is separate, not private.             |
| C-7 | **A code defect found while reading.** Explaining the Dockerfile in plain words exposed that three of them built with Node.js 26 and ran on Node.js 24. Fixed in its own commit (`e2fa5a6`).                                                                           | `FROM node:26-slim … AS build`, then `FROM gcr.io/distroless/nodejs24-debian13`.                                                              |

## 5. The README standard

Every example README follows this shape. The existing numbered sections (§1 to §11) stay: they are good reference, and other pages link to their anchors.

**1. An opening, before §1, in plain words:**

| Block                            | Answers                                        | Rules                                                                                                                          |
| -------------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| **What this is.**                | What is it, and for whom?                      | Two or three sentences. Names no tool before saying what it does.                                                              |
| **The problem it solves.**       | Why does it exist? What goes wrong without it? | Describes the situation without the example, in consequences a reader recognises (slow, error-prone, a breach, an audit fail). |
| **How it works**                 | What happens, in what order?                   | 3 to 6 numbered steps. Each step is something that happens to a change, the data or the infrastructure, not a tool name.       |
| **What you need / What you get** | Can I use it? What changes for me?             | Prerequisites, and the outcome in one line each.                                                                               |

**2. "How to read this page":** a table from the reader's goal ("Set it up", "Know what protects it") to the sections that answer it.

**3. "Words used on this page":** every term the page relies on, defined by what it means _here_. That includes plain-looking words with a precise meaning (digest, revision). Acronyms are spelled out on first use.

**4. In the body:** every "why" states a consequence for the reader (what breaks, what it costs, what it prevents); jargon is replaced or defined; every claim still matches the code. A reworded claim is checked against the file it describes.

**Not changed:** commands, file names, section headings and anchors, and the technical content.

## 6. Pilot: DevOps · Startup pipeline

| Measure                     | Before      | After       |
| --------------------------- | ----------- | ----------- |
| What / why / how / glossary | none        | all four    |
| Undefined acronyms          | 6           | **0**       |
| Terms defined               | 0           | 15          |
| Average sentence length     | 12.7        | 13.5        |
| Units over 25 words         | 4 %         | 1 %         |
| Length                      | 1,801 words | 3,117 words |

The page is longer: the opening, the reading guide and the glossary add about 1,300 words. The opening answers what, why and how in about 300 words, so a reader who stops there still understands the example.

Also corrected: the catalogue summary (C-6), the `.nvmrc` example (now 26, matching the images), and the Dockerfiles (C-7).

## 7. Rollout plan, after the pilot is reviewed (done, see §8)

1. **The other 17 READMEs**, one commit per discipline and collection, in increasing difficulty: the remaining pipelines, then the infrastructure stacks. Each reworded claim is checked against its file.
2. **The site copy:** the 18 catalogue summaries, the discipline and tier summaries, the home page and the two catalogue introductions, in English and French, to the same standard.
3. **A guard:** a test that fails if a README lacks the opening blocks or the glossary, or uses an acronym it never spells out.
4. **Re-measure** with the same script and record the results here.

## 8. Results, after the rollout

The rollout in §7 is done. All four steps are below, measured with the same script as §4.1, run on `main` and on this branch.

### 8.1 Measured (all 18 READMEs)

| Measure                                           | Before (`main`) | After the rollout |
| ------------------------------------------------- | --------------- | ----------------- |
| READMEs that answer what / why / how at the top   | 0 of 18         | **18 of 18**      |
| Undefined acronyms per README, strict rule (§8.2) | 20.1            | **0**             |
| Undefined acronyms per README, loose rule         | 14.1            | **0**             |
| Average sentence length                           | 11.9 words      | 12.8 words        |
| Sentences over 25 words                           | 3 %             | 6 %               |
| Sentences over 40 words                           | 6               | **0**             |
| Total length                                      | 57,936 words    | 81,225 words      |

**What got worse, and why.** The first pass of the new openings packed each "What you need" and "What you get" into one long sentence. Sentences over 40 words went from 6 to 38, and 32 of the 38 were in the new openings. The fix: those blocks became bullet lists. The 6 run-on sentences that were already on `main` were split as well. Sentences over 25 words are still at 6 %, against 3 % before. Most are the "What this is" and "The problem it solves" leads, which carry one full idea each. I kept them whole rather than cut them into fragments.

**Length.** The pages are about 40 % longer. The added words are the opening, the reading guide and the glossary. The numbered sections that follow are almost unchanged, so a reader who already knows the terms can skip to them through "How to read this page".

### 8.2 Acronyms: the first check had a loophole

The first acronym check treated any acronym inside brackets as spelled out. So "a cluster (EKS)" passed, although "cluster" does not explain EKS. A stricter check counts an acronym as defined only if one of these is true:

1. It is in the page's glossary.
2. It is written right after its expansion, as in "Elastic Kubernetes Service (EKS)".
3. It is followed by its expansion in brackets, as in "EKS (Elastic Kubernetes Service)".

The strict check found 67 acronyms that the loose one had passed. All 67 are now in their page's glossary (commit `42ba6ac`). One limitation is kept on purpose: the check cannot tell whether the words before "(AWS)" really are its expansion, so it trusts them. Reading the pages covers that case.

### 8.3 The guard

`tests/readme-standard.test.ts`, with its helpers in `tests/readme-standard.ts`, fails the build if any README:

- is missing one of the seven opening blocks, or has them out of order;
- has fewer than 3 or more than 6 steps under "How it works";
- uses an acronym that the strict rule does not count as defined.

A short list of acronyms every reader knows (HTTP, URL, JSON, YAML, API, CPU and similar) is accepted without a definition. The list is in `ACCEPTED_ACRONYMS`.

Adding these tests made the catalogue link test time out. It was the first test to load the catalogue, which takes 4–5 seconds. `tests/catalog.test.ts` now loads the catalogue once in a file-level `beforeAll` with a 30-second limit, so no single test pays that cost.

### 8.4 The site copy

- **The 18 catalogue cards:** each summary rewritten in plain words, in English and French. They are 41–54 words in English and 50–69 in French, under the schema's limits of 70 and 90.
- **The 6 discipline summaries** (3 pipeline disciplines, 3 infrastructure disciplines): rewritten the same way.
- **The two catalogue introductions** (`catalog.intro`, `infra.intro`) and **the two home page introductions** (`home.catalogIntro`, `infra.homeIntro`): rewritten in English and French. Each says what the reader will find and what it is for, before naming the tools.

### 8.5 Claims checked against the code

Before each commit, every sentence in the new openings and glossaries was checked against the file it describes. Most errors were in **my own first drafts** of the openings, not in the pages on `main`. Simplifying a page makes it easy to say more than the code does. They were all fixed before commit. The first-draft column paraphrases the drafts, which were never committed. The list is here so the same mistakes can be looked for in later edits.

| Example                       | The first draft said                           | The code says                                                                                                            |
| ----------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| DevSecOps · Startup pipeline  | Trivy scans only what the pull request changes | Trivy scans the whole repository; what is gated on is new findings                                                       |
| DevSecOps · Startup infra     | alerts went to "the team"                      | alerts go to the addresses in `alert_emails`; GuardDuty publishes findings every 15 minutes                              |
| DevSecOps · Scale-up pipeline | a Node.js service                              | any service with a Dockerfile; the example Dockerfile is the Node.js one                                                 |
| DevSecOps · Scale-up infra    | `main` applies the pull request's plan         | `main` plans again and applies that saved plan. Object Lock defaults to GOVERNANCE mode, which an administrator can lift |
| DevSecOps · Enterprise infra  | the rollout order was in §11                   | it is in §6.6                                                                                                            |
| DevOps · Enterprise infra     | one deploy identity                            | 2 Terraform GitHub Apps, plus the pipeline's `gitops-writer`                                                             |
| MLOps · Startup infra         | CI can grant deploy rights                     | CI can grant `roles/run.developer` at project level, and nothing else                                                    |
| MLOps · Enterprise pipeline   | an automatic canary that needs a GPU           | the canary analysis is started by hand (`ml-canary.yml`), and the example runs without a GPU                             |

**One change to `main`'s content:** DevSecOps · Enterprise referenced the ZAP scanner by a tag that can move. It is now pinned to `2.17.0` by digest (commit `e770e01`), and its README no longer lists that as a limitation.

### 8.6 How to check these numbers

- The guard: `npx vitest run tests/readme-standard.test.ts`.
- The whole site: `npm run verify`. It passes: 115 tests, the build, and 76 prerendered routes with hashed CSP.
- The catalogue: `bash scripts/lint-catalog.sh`. It passes for all 18 examples.
- The measurement script itself stayed outside the repository: its rules now live in the guard.

## Sources

- Diátaxis, source repository: <https://github.com/evildmp/diataxis-documentation-framework> (`source/reference.rst`, `source/explanation.rst`, `source/how-to-guides.rst`); site: <https://diataxis.fr/>
- Canonical, "Diátaxis, a new foundation for Canonical documentation": <https://ubuntu.com/blog/diataxis-a-new-foundation-for-canonical-documentation>
- Measuring script: kept outside the repository during the audit; its rules became the guard test (§8.3).
