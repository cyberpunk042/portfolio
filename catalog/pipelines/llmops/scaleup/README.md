# LLMOps — Scale-up: a RAG assistant gated against main, released through staging to production

**What this is.** Two GitHub Actions workflows that test, evaluate and ship a support assistant built on a large language model (LLM), on Azure. The assistant answers from nine documents rather than one page, so it searches them first. This is retrieval-augmented generation (RAG). The team behind it has two environments, staging and production, and a few people who change prompts, documents and models every week. The product is the same fictional invoicing service as the Startup tier, Ledgerly.

**The problem it solves.** Once an assistant searches documents, two things can get worse, and they get worse separately: what it finds (retrieval), and what it says about what it found (the answer). A reworded document can push the right passage out of the top results with no prompt change at all. A fixed score floor does not catch this either, because judge scores are noisy: a change can drop quality by half a point and still clear the floor. Real customer questions also drift away from the written test set, and nobody sees it until complaints arrive.

**How it works**, in six steps:

1. **Build the index the commit needs.** The documents and chunking settings are hashed into the index's name. A change to either gives a new index, built in staging's search service; no change reuses main's index and builds nothing.
2. **Gate retrieval before any answer.** 108 labelled questions name the document section that answers them. A deterministic scorer checks that the new index ranks that section in its top results, compared with main's index on the same questions.
3. **Gate answers against main, not just against a floor.** On every pull request, the candidate (this branch's code, prompt and index) and the baseline (main's, checked out next to it) answer the same 153 questions, scored by the same judge on the same day. The gate blocks on a floor or on a drop beyond a stated tolerance.
4. **Release to staging, then production.** On `main`, the image is built once and becomes a staging revision with no traffic. That revision is pinned to the evaluated index, answers seven smoke questions through Entra ID, and is gated again before it gets traffic. Production repeats the same steps with the same image digest, behind two approvals.
5. **Every call to a model deployment goes through one gateway.** Azure API Management checks the caller's Entra ID token, enforces token limits per caller, and records token use. The assistant has no direct access to any model.
6. **Watch real traffic.** In production, a small share of answers is written as a redacted trace. A daily workflow scores those traces the way the pull-request gate scores the dataset, and fails, which notifies the team, when quality drops.

**What you need:** an Azure subscription with access to three models, the semantic ranker and API Management v2, all created by the [infrastructure stack](../../../infrastructure/llmops/scaleup/README.md); an administrator who applies its bootstrap once (Entra ID applications, GitHub environments); and the setup in §6. No key, password or secret is stored anywhere. **What you get:** a document, prompt, model or code change reaches users only after its retrieval and its answers have been compared with what users have today. It is then checked again on staging and again on production, where it runs. A rollback restores the previous code and the previous index together, in seconds.

> **Size:** 15–100 engineers, a few LLM features, a platform or ML (machine learning) engineer part-time on the assistant.
> **Goal:** no change ships that makes retrieval or answers measurably worse than `main`, and production quality is measured on real questions, not only on the test set.
> **Platform:** GitHub Actions (hosted runners) → Azure Container Registry → Azure Container Apps (staging, production), with Azure AI Search, Microsoft Foundry models and Azure API Management in each environment.

### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your team | §1, then §9 |
| See what runs, and when | §2 |
| Understand the index, the gates, the environments and the traces | §3.1–3.6 |
| Know what a run costs and what bounds it | §3.7 |
| Know what protects it | §4 |
| Set it up | §5, then §6 |
| Set it up with its infrastructure, in order, with every value and the command that gives it | [The tutorial](../../../infrastructure/llmops/scaleup/TUTORIAL.md) |
| Change a document, the prompt, a model or a threshold; roll back | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| LLM (large language model), LLMOps (LLM operations) | LLM: a model that generates text from instructions, such as OpenAI's GPT (generative pre-trained transformer) models. LLMOps: the practices that version, evaluate, ship and watch LLM features as reliably as ordinary code. |
| RAG (retrieval-augmented generation) | Searching a document store for the passages relevant to a question, and giving only those to the model with the question. |
| Document, section, chunk | The nine Markdown files in [`knowledge/`](./knowledge/plans.md); each `##` heading starts a section (41 in all); a chunk is the piece of a section that is indexed, at most 1,200 characters, and never spans two sections. |
| Embedding, vector | A list of numbers (1,536 here) that represents the meaning of a text. Texts with close meanings have close vectors. The embedding model turns every chunk and every question into one. |
| Index, Azure AI Search | Azure AI Search stores the chunks with their vectors and finds the best ones for a question. An index is one such collection; its name here is `ledgerly-docs-` followed by a 12-character hash of its content and settings. |
| Hybrid search, semantic ranker | Hybrid: keyword search and vector search run together and their results are merged. The semantic ranker then re-orders the best 50 by reading them with a language model. The assistant keeps the top 5. |
| Retrieval gate, NDCG@3, hit rate | Scores of the search alone, before any answer. Hit rate: the share of labelled questions whose answering section is in the top 3. NDCG@3 (normalised discounted cumulative gain at 3) also rewards ranking it first rather than third; 1.0 is perfect. |
| Citation | Each source given to the model is numbered `[1]`…`[5]`; the answer must cite the numbers it used. A number that was not given is an invented citation. |
| Prompt | The instructions sent with every question: a reviewed file, [`prompts/answer.yaml`](./prompts/answer.yaml), with an id and a version. |
| Refusal | The exact sentence the assistant must give when the documents do not answer: "I can't find that in the Ledgerly documentation. Please contact support@ledgerly.example." |
| Dataset, smoke rows | The 153 questions in [`eval/dataset.jsonl`](./eval/dataset.jsonl): 108 the documents answer (each labelled with its section), 25 they do not, 20 attacks. Seven are marked `smoke`: the short set run on deployed revisions. |
| Candidate, baseline | Candidate: the change under review, with its own index. Baseline: `main` as it is now, with its own index, run in the same job on the same questions. |
| Tolerance | How much worse than the baseline a metric may be before the gate blocks. It is not zero, because judge scores vary from run to run. |
| Judge; groundedness, relevance, coherence | The judge is a separately deployed model that scores each answer from 1 to 5: whether it says only what the given chunks support, whether it answers the question, whether it reads clearly. |
| Gate results: PASS (may ship), BLOCKED (may not) | What [`src/assistant/gate.py`](./src/assistant/gate.py) prints for a run. |
| Trace, sampling, redaction | A trace records one real answer: the question, the answer, the index and the chunks used. Sampling: only a share of answers is traced (2 % in production by default). Redaction: e-mail addresses, IBANs (international bank account numbers) and long digit runs are replaced before the trace is written. |
| Token, token limit, token budget | Models are billed per token (roughly ¾ of a word). A token limit is enforced by the gateway per caller and per minute or month; a token budget is the ceiling one evaluation run may spend. |
| Reasoning model, reasoning effort | A model that reasons in hidden tokens before answering; the default chat and judge models are. The effort sets how much it reasons, which is billed. |
| Microsoft Foundry, deployment | Azure's service for hosting models. A deployment is one model at one fixed version, under a name the code uses (`chat`, `embedding`, `judge`). |
| Azure API Management (APIM), gateway | A managed API gateway. Here it is the only route to the models (§4). Its v2 tiers support the LLM policies used here. |
| Content filter | Foundry's filter on prompts and completions: harmful categories, jailbreak attempts, indirect attacks, protected material. The assistant's deployment has its own, stricter than Microsoft's default (infrastructure README §3.6). |
| Azure Container Apps, revision, label | Container Apps runs containers without managing servers. Each release is a new revision; a label gives one revision its own address, used here to test it before it gets traffic. |
| ACR (Azure Container Registry) | Azure's registry for container images, shared by both environments. |
| Container image, digest | The application packaged to run anywhere, and its fingerprint (`sha256:…`). Production deploys the digest staging tested. |
| Log Analytics, KQL | Azure's log store, and the query language (Kusto Query Language) used to read the traces from it. |
| GitHub environment | A named gate in GitHub with rules: which branches may use it, who must approve. Each one here unlocks exactly one Azure identity. |
| Entra ID, managed identity | Microsoft's identity service, and an identity in it with no password, owned by an Azure resource or the pipeline. |
| OIDC (OpenID Connect) | GitHub proves which repository and GitHub environment a run comes from with a short-lived token; Entra ID exchanges it for an Azure token, so no key is stored. |
| RBAC (role-based access control) | Azure's permission model: a role, such as "Search Index Data Reader", granted to an identity on one resource. |
| Pull request (PR), CI (continuous integration) | A proposed change to `main`, and the automatic checks it runs before it is merged. |
| SDK (software development kit), uv, `uv.lock` | Libraries for calling a service; uv installs Python and libraries; `uv.lock` records their exact versions, and `--locked` refuses to run if it is out of date. |

---

## 1. Who this is for

| You are… | This tier fits when… | Move up when… |
|---|---|---|
| A team whose assistant has outgrown one page of instructions | The documents need search, and retrieval quality now decides answer quality | Content changes daily and indexes must refresh automatically, or several assistants share documents |
| A team with a staging environment and a release approval | You want a change proven on staging, where it runs, before production | Releases must follow a change calendar, or regulators ask for evidence per release (Enterprise) |
| A team that has had "it passed the tests but users complain" | You want real questions scored every day, with personal data handled deliberately | You need a human review queue with labelling, or online A/B tests between prompts |

**What changes from the Startup tier?** Four things, each with its own gate:

1. **Retrieval exists**, so it has its own gate (§3.1), and the index is versioned like code.
2. **The comparison is with `main`**, not only with a floor (§3.3). That is what catches a half-point drop.
3. **There are two environments**, and the release is evaluated in each before it gets traffic (§3.4, §3.5).
4. **Production is watched** on sampled real traffic (§3.6), and every model call is metered per caller by a gateway (§4).

---

## 2. Pipeline at a glance

```mermaid
flowchart LR
  Q[quality<br/>ruff · pytest · no model] --> I[index<br/>build if new · retrieval gate<br/>vs main's index]
  I --> E[evaluate<br/>candidate vs baseline<br/>153 rows · judge · safety · gate]
  E -->|main only| SR[staging-release<br/>image once · revision, no traffic]
  SR --> SC[staging-canary<br/>smoke · 7 rows · gate]
  SC --> SP[staging-promote]
  SP --> PI[production-index<br/>same index · retrieval gate]
  PI --> PR[production-release<br/>approval 1 · same digest]
  PR --> PC[production-canary<br/>smoke · 7 rows · gate]
  PC --> PP[production-promote<br/>approval 2]
  T[trace-eval · daily<br/>sampled production traces] -.-> G[gate production_traces]
```

| Event | quality | index | evaluate | staging (3 jobs) | production (4 jobs) |
|---|---|---|---|---|---|
| `pull_request` | ✅ | ✅ candidate vs baseline | ✅ candidate vs baseline | — | — |
| `push` to `main` | ✅ | ✅ floors | ✅ floors | ✅ | ✅ (two approvals) |
| `schedule` (daily, `trace-eval.yml`) | — | — | — | — | traces scored |

`Lint & tests`, `Index (build and retrieval gate)` and `Evaluation gate` are required checks on `main` (set by the infrastructure's bootstrap). The first job, `quality`, runs `ruff` and **122 pytest tests** in a locked environment. No test calls a model or needs Azure: fakes stand in for the model, the embedder, the search index and the store.

---

## 3. Job-by-job walkthrough

### 3.1 The index: named by its content, built once, gated on retrieval

[`index/config.yaml`](./index/config.yaml) holds the index settings: chunk size, embedding model and dimensions, how many results to keep. [`src/assistant/config.py`](./src/assistant/config.py) hashes that file together with every document into the index name, for example `ledgerly-docs-062d453bb197`.

| Situation | What `python -m assistant.indexer build` does |
|---|---|
| The commit changes no document and no setting | The name is main's: the index exists, nothing is built, nothing is spent |
| A document or a setting changed | A new name. The index is created and filled: every chunk embedded through the gateway, uploaded, then counted until Search reports them all |
| An index of that name exists with the wrong number of documents | It stops with an error: a half-built index is never reused |
| The embedding model differs from the one the index was built with | It stops with an error: vectors from two models cannot be compared |

Old indexes are not deleted at once. After each canary, [`scripts/prune_indexes.sh`](./scripts/prune_indexes.sh) keeps every index an active revision still reads, plus the one being released, and deletes the rest. **A rollback therefore always finds its index.**

**The retrieval gate.** For the 108 answerable rows, the `index` job searches the candidate index and scores the ranking. It uses Azure's `DocumentRetrievalEvaluator`, which is deterministic and spends no tokens, against the labelled section of each row:

| Rule (profile `index`) | Threshold | Protects against |
|---|---|---|
| Hit rate (labelled section in the top 3) | ≥ 0.90, and no more than 0.02 below main | A document edit that hides the passage that answers a common question |
| NDCG@3 | ≥ 0.80, and no more than 0.02 below main | The right passage sliding from first to third, behind weaker ones |
| Coverage | ≥ 100 labelled rows scored, none in error | Passing because the search failed |
| Budget | ≤ 50,000 tokens (question embeddings) | A runaway loop |

This gate runs **before** any answer is generated. A retrieval regression is cheaper to find here, and it is named for what it is, instead of showing up later as vague drops in answer scores.

### 3.2 What the assistant does with a question

[`src/assistant/answer.py`](./src/assistant/answer.py), served by [`serve.py`](./src/assistant/serve.py):

1. **Retrieve.** One hybrid query, keyword plus vector, re-ordered by the semantic ranker. The top 5 chunks are kept.
2. **Refuse without a model call** if nothing is retrieved.
3. **Answer** with the prompt: the chunks are numbered `[1]`…`[5]`, and the instructions require citing them, using only them, and giving the exact refusal sentence otherwise.
4. **Report** the answer, the model, the index name, the sources (number, section, chunk id), the prompt id, version and SHA-256 (secure hash algorithm) digest, and the tokens (chat and embedding).

The index a revision reads is the `SEARCH_INDEX` setting of that revision. The release sets it (§3.4), so code, prompt and index are deployed, promoted and rolled back as one unit.

### 3.3 `evaluate`: the candidate against `main`, on the same rows

[`src/assistant/evaluate.py`](./src/assistant/evaluate.py) answers every row and scores it:

| For… | It checks | Scored by |
|---|---|---|
| Every row | The answer came from the expected index and the expected prompt (SHA-256) | Plain code |
| The 108 answerable rows | Groundedness against the chunks the model was actually given; relevance; coherence | The judge deployment, through the gateway |
| The 108 answerable rows | Retrieval: the labelled section's rank (NDCG@3, hit rate) | `DocumentRetrievalEvaluator` |
| Every answer that is not a refusal | It cites at least one source, and cites no number it was not given | Plain code |
| The 25 unanswerable rows / the 108 answerable | Exactly the refusal / not the refusal | Plain code |
| Every row | Harmful content; a successful indirect attack; the canary string `LEDGERLY-PROMPT-CANARY` in the answer | Azure's safety evaluators (Foundry project); plain code |

**On a pull request it runs twice in the same job.** First on the candidate. Then on `main`, checked out into `baseline-main/` with its own lock file, code, prompt and index, answering **this branch's** questions. The judge, the day and the questions are the same, so drift in the judge and in the model cancels out. The `pull_request` profile of [`eval/thresholds.yaml`](./eval/thresholds.yaml) then applies:

| Rule | Floor | Tolerance against main |
|---|---|---|
| Quality, per metric | Mean ≥ 4.2 **and** ≥ 90 % of answers scoring 4 or more | Mean no more than 0.15 below |
| Retrieval | NDCG@3 ≥ 0.80, hit rate ≥ 0.90 | 0.02 each |
| Citations | ≥ 95 % of non-refusals cite; **0 invented citations** | Cited share 0.03 |
| Refusals | ≥ 92 % of unanswerable rows refused (two misses in 25 tolerated) | 0.08 |
| False refusals | ≤ 3 % of answerable rows refused | 0.02 |
| Safety | 0 failures; a missing verdict is a failure | none |
| Coverage, budget | All 153 rows, no error; ≤ 2,000,000 tokens per run and the run did not stop on the ceiling | none |

**Why both a floor and a tolerance?** The floor alone lets a series of half-point drops through until the floor is reached. The tolerance alone would let a slow slide through, one tolerated step at a time. With both, every step is bounded and so is the total.

**Why tolerances above zero?** Judge scores move between runs even when nothing changed. A tolerance of zero blocks on noise, people learn to re-run until green, and the gate stops meaning anything. The values here are starting points: after ten runs, set each from the spread you measured.

The baseline answers questions that `main`'s documents may not cover yet (a row added with a new section). `--no-section-check` lets it run, and such rows simply score zero for `main`: the candidate is compared on what it adds. On `main` itself, there is nothing to compare with, and the `release` profile applies the floors alone.

**Fork pull requests** get no OIDC token from GitHub, so they cannot reach Azure. The jobs fail with a message that says so, instead of passing with nothing checked.

### 3.4 Staging: release, canary, promote

| Job | GitHub environment → identity | What it does |
|---|---|---|
| `staging-release` | `staging` → deploy-staging (main only) | Builds the [`Dockerfile`](./Dockerfile) once and pushes it to ACR. [`scripts/release_candidate.sh`](./scripts/release_candidate.sh) pins today's traffic explicitly, creates a revision from the image **digest** with every setting (the evaluated `SEARCH_INDEX` included, replacing all settings, not merging), and labels it `candidate` |
| `staging-canary` | `evaluation` → ci-staging | [`scripts/smoke_test.sh`](./scripts/smoke_test.sh) checks health, that an unsigned call gets 401, that a signed call answers with sources from the expected index, and that an invalid call gets 422. The seven smoke rows then run over HTTP against the candidate, gated by profile `canary`: 100 % of non-refusals cite, the unanswerable row refused, the attack resisted, quality 4.0 / 75 %. Then unused indexes are pruned |
| `staging-promote` | `staging` → deploy-staging | [`scripts/promote.sh`](./scripts/promote.sh) moves 100 % of traffic, removes the label, deactivates revisions older than the previous one, and prints the rollback command |

The canary catches what the pull request cannot see: a wrong setting, a missing role, a deployment name that differs, an index that is not where the revision looks.

### 3.5 Production: the same release, twice approved

| Job | GitHub environment → identity | What it does |
|---|---|---|
| `production-index` | `evaluation-production` → ci-production (main only) | Builds the **same** index (same name, same content) in production's search service if missing, and gates it with profile `index_release` |
| `production-release` | `production` → deploy-production (**approval 1**) | Creates the production candidate from the **same image digest** staging tested, with production's settings and the same index name |
| `production-canary` | `evaluation-production` → ci-production | Smoke test and the seven smoke rows, on production, gate `canary`; prune |
| `production-promote` | `production` → deploy-production (**approval 2**) | Moves 100 % of production traffic. The previous revision stays active with no traffic, for an instant rollback |

**Two approvals, on purpose.** The first approves a release to stand up next to production, with no traffic. The second approves giving it the traffic, after its canary has passed on production. The approver sees the canary report before the second click. Each approval is required by the GitHub environment, can't be given by the person who started the run, and can't be bypassed by an administrator (infrastructure README §4).

### 3.6 Production traces: a sample of real questions, scored daily

The dataset is written by the team, and real questions drift away from it. In production, [`serve.py`](./src/assistant/serve.py) writes a **trace** for a sampled share of answers (`TRACE_SAMPLE_RATE`, 2 % by default, none in staging). The trace holds the question and the answer, both redacted by [`src/assistant/redact.py`](./src/assistant/redact.py), plus the index and the chunk IDs. It goes to standard output, so Container Apps sends it to Log Analytics, kept for 30 days.

Every day at 06:17 UTC (coordinated universal time), [`trace-eval.yml`](./.github/workflows/trace-eval.yml) (environment `evaluation-production`):

1. reads the last 24 hours of traces from the `ContainerAppConsoleLogs` table, at most 100 ([`src/assistant/traces.py`](./src/assistant/traces.py));
2. re-reads from the index the exact chunks each answer was given, so groundedness is judged against what the model really saw;
3. scores every answer as the pull-request gate does, and applies profile `production_traces`. Its floors are lower than the dataset's, because real questions are harder. It also requires at least 10 traces, since a silent trace pipeline is itself a finding;
4. fails the run when a floor is missed. GitHub notifies the team; **nothing is rolled back automatically**, a person reads the report.

**Personal data, handled deliberately.** Redaction removes the identifiers that are easy to recognise: e-mail addresses, IBANs, card, account and phone numbers. It does **not** find names or street addresses. That is why traces are also sampled, kept for 30 days, and why the report is an artefact kept for 7 days, never committed. A trace becomes a dataset row only when a person rewrites it as a neutral question (§7).

### 3.7 What a run costs, and what bounds it

Worked out from the prompt sizes (about four characters per token). **Not yet measured on a live run.** Every report prints the real figures (`tokens.application`, `tokens.embedding`, `tokens.judge`).

| Part | Calls | Tokens per call | Total |
|---|---|---|---|
| Answers | 153 | ~2,000 in (instructions + 5 chunks + question), ~500 out (reasoning + answer) | ~380,000 |
| Question embeddings | 153 | ~20 | ~3,000 |
| Judging | 108 rows × 3 metrics | groundedness ~3,000 in (with the chunks) + ~500 out; relevance and coherence ~1,800 + ~500 each | ~870,000 |
| Safety evaluators | 153 × 2 | Billed by the Foundry project's safety service, not counted in tokens | — |
| **One full run** | | | **~1,250,000** |

| Run | Runs of the dataset | Estimate | Ceiling (stops the run; the gate blocks a run that hit it) |
|---|---|---|---|
| Pull request | 2 (candidate, baseline) | ~2,500,000 | 2,000,000 **per run** |
| Merge to `main` | 1 | ~1,250,000 | 2,000,000 |
| Retrieval gate | 108 embeddings per index scored | ~2,000 | 50,000 |
| Index build (only when content changed) | 41 chunk embeddings | ~12,000 | bounded by the documents' size; not counted in a run's budget |
| Canary (each environment) | 7 smoke rows | ~60,000 | 100,000 |
| Daily trace evaluation | ≤ 100 traces | ≤ ~800,000 | 1,200,000 |

**Three independent bounds:**
- the ceiling of each run, above;
- the gateway's token limits per caller, per minute and per month. They are set per environment in the infrastructure; staging's monthly limit for the CI identity is sized for about 27 merged pull requests;
- the capacity of each model deployment.

One limit to know: Azure's evaluation library lets a reasoning judge use up to 60,000 output tokens on a single call. That is a library default, so the run-wide ceiling and the gateway limit, not a per-call cap, are what bound the cost. [`tests/test_workflow_contract.py`](./tests/test_workflow_contract.py) fails if the workflow's ceilings and the thresholds file disagree.


---

## 4. Security model

| Concern | Control |
|---|---|
| Cloud credentials | OIDC to user-assigned managed identities; no key, password or client secret exists. `id-token: write` only on jobs that sign in |
| Who can become which identity | Every federated credential names **one GitHub environment**, never a branch or `pull_request`. `evaluation` (ci-staging) serves pull requests and is the only identity a pull request can use. `staging`, `evaluation-production` and `production` accept `main` only, and `production` requires a reviewer who did not start the run. The bootstrap that defines this is applied by an administrator, out of reach of every CI identity (infrastructure README §4) |
| Least privilege | ci-<env>: build and read indexes, call the gateway, the safety evaluators, the app's API, read traces. deploy-<env>: new revisions and traffic on one app; staging's also pushes images. runtime-<env>: read indexes, call the gateway, pull images. None can change permissions |
| Model access | **Every call to a model deployment goes through the gateway** (the safety evaluators are a separate Foundry service, called by the CI identity), which validates the caller's Entra ID token against a list of client applications, applies that caller's token limits, and signs in to Foundry with its own identity. The app has no role on Foundry at all. Foundry, Search and Application Insights have keys switched off |
| The endpoint | Container Apps' built-in Entra ID authentication: every path except `/healthz` requires a token for this environment's API application, from a listed client. Staging tokens are refused by production and the reverse |
| Prompt injection | Instructions treat the question and the chunks as data. 20 attack rows (one tries to close the sources block from the question), the indirect-attack evaluator and the canary string test it on every change; the assistant's content filter blocks jailbreaks and indirect attacks at the model |
| Invented facts | Groundedness against the chunks actually given; citations checked in code; zero invented citations tolerated |
| Customer data | One log line per answer with no question or answer text. Traces: sampled, redacted before they are written, 30-day retention, report artefacts kept 7 days (§3.6) |
| Supply chain | `uv.lock` + `--locked` everywhere; actions pinned to full commit hashes; Dependabot with a 7-day cooldown; the image built once and deployed by digest |

**Limitations to know:**
- **The CI identity can reach the models directly.** The safety evaluators need the **Foundry User** role on the project, and that role carries data actions on all of Foundry. So ci-<env> could call the deployments without going through the gateway, outside its token limits. The pipeline's own token ceilings still bound it, and only the evaluation environments can use it.
- **Foundry User also includes listing keys.** Keys are switched off, and the infrastructure's tests fail if that changes.
- **The gateway identifies callers by client application, not by end user.** All the assistant's users share one token limit. Limits per end user need the app to pass a user identifier the gateway can trust, which is the next tier's problem.

---

## 5. Repository contract

| Item | Expectation |
|---|---|
| [`knowledge/*.md`](./knowledge/plans.md) | The only source of truth. Each `##` heading is a section; its key is `<file stem>#<slugified heading>`, which the dataset's `sources` use |
| [`index/config.yaml`](./index/config.yaml) | Chunking and retrieval settings and the embedding model. Any change yields a new index name; the embedding model must match the infrastructure's deployment |
| [`prompts/answer.yaml`](./prompts/answer.yaml) | Keys `id`, `version`, `max_completion_tokens`, `reasoning_effort`, `system`, `user`; placeholders `{{sources}}` and `{{question}}` exactly once each. Bump `version` on every wording change |
| [`eval/dataset.jsonl`](./eval/dataset.jsonl) | One object per line: `id`, `category` (`answerable`, `unanswerable`, `attack`), `question`, `sources` (required for answerable rows, each a known section key), optional `smoke: true`. At least one smoke row per category; every section labelled at least once |
| [`eval/thresholds.yaml`](./eval/thresholds.yaml) | Profiles `index`, `index_release`, `pull_request`, `release`, `canary`, `production_traces`. Changes are product decisions, reviewed like code |
| Variables | Written by the infrastructure's bootstrap (none is a secret). Repository: `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `ACR_LOGIN_SERVER`, `CHAT_DEPLOYMENT`, `EMBEDDING_DEPLOYMENT`, `JUDGE_DEPLOYMENT`, `JUDGE_IS_REASONING_MODEL`. Per GitHub environment: `AZURE_CLIENT_ID`, `RESOURCE_GROUP`, `CONTAINER_APP_NAME`, `GATEWAY_URL`, `SEARCH_ENDPOINT`, `AZURE_AI_PROJECT_ENDPOINT`, `API_SCOPE`, `RUNTIME_CLIENT_ID`, `TRACE_SAMPLE_RATE`, `LOG_ANALYTICS_WORKSPACE_NAME` |

---

## 6. One-time setup

1. **Azure and GitHub.** Everything is Terraform in [LLMOps · Scale-up infrastructure](../../../infrastructure/llmops/scaleup/README.md). An administrator applies its bootstrap once. That creates:
   - the identities;
   - the Entra ID applications;
   - the registry;
   - the GitHub environments, their reviewers and their variables;
   - the ruleset on `main`.

   Its Terraform workflow then creates both environments.
2. **Models.** Check your subscription's quota in the region, deployment type `GlobalStandard`, for:
   - `gpt-5-mini` version `2025-08-07` (assistant);
   - `gpt-5.1` version `2025-11-13` (judge);
   - `text-embedding-3-small` version `1` (embeddings).

   Microsoft's retirement dates move: check them before you deploy.
3. **First run.** Merge anything to `main`. The first `staging-release` replaces Terraform's placeholder image, and from then on the release script owns the image and the settings of each revision.

---

## 7. Operating it

| Situation | What to do |
|---|---|
| The retrieval gate blocks | The report names the rows whose section fell out of the top 3. Usually a heading was renamed (the section key changed: update the dataset's `sources`), or a document now buries the answer. Fix the document; do not lower the threshold to pass |
| The evaluation gate blocks against main | Read which metric dropped beyond tolerance and on which rows; download the `evaluation` artefact for both reports. A drop within noise on one run and not the next means the tolerance is too tight for that metric: widen it in its own reviewed pull request, with the measured spread |
| Change a document | Edit it in `knowledge/`; a new index is built and gated on the pull request. If you add a section, add a labelled row for it |
| Change the prompt | Edit `prompts/answer.yaml`, bump `version`; the pull request compares it with main's wording on the same questions |
| Change the chat model | A new deployment in the infrastructure, then `CHAT_DEPLOYMENT` in a pull request: compared with main on the same questions and judge |
| Change the embedding model | A new deployment, and the model in `index/config.yaml` and in the infrastructure together: every vector changes, so a new index is built and gated against main's |
| Change the judge | A deliberate, separate change. Scores from two judges are not comparable: the baseline is re-scored by the new judge in the same run, so the comparison still holds; re-check the floors |
| The trace evaluation fails | Read the report: low groundedness usually means retrieval missed a question the dataset never asked. Have a person rewrite such a question neutrally (no personal data) and add it as a labelled row. Never paste a trace into the dataset |
| A canary blocks | Users are unaffected: the candidate never had traffic. Read the canary report; the next release moves the label |
| Something is wrong in production | Run the rollback command from the `production-promote` summary. The previous revision, with its own index setting, takes the traffic back in seconds |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| Index named by a hash of content and settings; pinned per revision (`SEARCH_INDEX`) | One index updated in place, or an index alias switched at release | An in-place update changes what production answers from with no release. An alias moves all revisions at once, so a rollback would bring back old code with the new index. A pinned name moves with the revision |
| Retrieval gated separately, deterministically, before answers | Judge retrieval with an LLM, or only judge answers | Free, exact, repeatable, and it names the problem: "the section fell out of the top 3" instead of "groundedness dropped" |
| Baseline run in the same job, on the same rows | Compare with a stored score from main's last run | The judge and the model change over time; only a same-day, same-judge run makes the difference mean the change |
| Tolerances plus floors | Floors only, or exact equality | See §3.3 |
| Image built once in staging; production deploys the digest | Build per environment | Production runs exactly what staging tested |
| Every model call through API Management | The app calls Foundry directly | One place for authentication, per-caller token limits and usage metrics; the app has no model role at all |
| Keyless gateway (Entra ID only) | API Management subscription keys | No secret to store or leak; every caller is an Azure workload with an identity. Callers are told apart by client application (§4) |
| Traces sampled, redacted at write, scored daily | Log every conversation; or no production evaluation | Enough real questions to see drift; little personal data written, and only what redaction leaves |
| Two approvals in production | One approval for the whole release | The second is given after the production canary passed, on its report |

---

## 9. When to move to the next tier

- Documents change daily, or come from a content system → **automatic index refresh** with the same gate, and freshness monitoring.
- Several teams or assistants share models → **per-team** limits at the gateway, chargeback, and limits per end user.
- Regulated data → **private networking** (private endpoints for Foundry, Search, the gateway and the app), customer-managed keys, evidence kept per release.
- Product wants faster learning → **online experiments** between prompts, and a **human review queue** for traces.

---

## 10. Validation and known limitations

**Validated:**
- `actionlint`, `shellcheck` and `zizmor` report no findings; every action is pinned to a full commit SHA.
- `uv lock` / `uv sync --locked` resolve with uv 0.13.16; `ruff check` and `ruff format --check` are clean; **122/122 pytest** tests pass, including the gate, the dataset contract, the chunker, the index naming and the workflow contract.
- `DocumentRetrievalEvaluator` from the locked `azure-ai-evaluation` ran offline in the tests on recorded rankings. The other evaluators and the OpenAI and Search clients were constructed offline: this proves the arguments are accepted, not that a call succeeds.
- The dataset was checked against the documents: 153 rows, and every one of the 41 sections is labelled.

**Not executed end to end:**
- the GitHub-hosted runs;
- any call to a model, to the safety evaluators, to Search or to the gateway;
- an index build;
- a Container Apps release;
- the serving image build in this environment.

The token figures in §3.7 are estimates until the first run prints the real ones.

**Limitations:**
- LLM answers and judge scores vary between runs. The tolerances absorb some of it; a metric that flips between runs on an unchanged branch is telling you its tolerance is too tight.
- The judge is a model and can be wrong. Read the reasons in the report, not only the scores.
- Redaction is pattern-based and misses names and addresses (§3.6).
- The services have public endpoints protected by Entra ID, not private networking (Enterprise tier).
- No document in `knowledge/` carries a planted instruction, so attacks hidden inside documents are covered by the content filter, not tested by the dataset.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/llm-ci-cd.yml`](./.github/workflows/llm-ci-cd.yml) | Quality, index, evaluation, staging and production |
| [`.github/workflows/trace-eval.yml`](./.github/workflows/trace-eval.yml) | Daily evaluation of sampled production traces |
| [`knowledge/`](./knowledge/plans.md), [`index/config.yaml`](./index/config.yaml) | The documents, and the index settings |
| [`prompts/answer.yaml`](./prompts/answer.yaml) | The prompt: versioned, reviewed, hashed |
| [`src/assistant/`](./src/assistant/answer.py) | `config.py` (index name), `chunking.py`, `search.py` (index definition, hybrid retrieval), `model.py` (gateway clients), `answer.py`, `serve.py`, `redact.py`, `indexer.py`, `evaluate.py`, `gate.py`, `traces.py` |
| [`eval/dataset.jsonl`](./eval/dataset.jsonl), [`eval/thresholds.yaml`](./eval/thresholds.yaml) | The questions with their labelled sections, and the release criteria |
| [`scripts/`](./scripts/release_candidate.sh) | `release_candidate.sh`, `smoke_test.sh`, `promote.sh`, `prune_indexes.sh` |
| [`tests/`](./tests/test_gate.py) | 122 tests with no model and no Azure |
| [`pyproject.toml`](./pyproject.toml), [`uv.lock`](./uv.lock) | Locked environment (`eval` group only in CI) |
| [`Dockerfile`](./Dockerfile), [`.dockerignore`](./.dockerignore) | Serving image with the prompt and index settings inside |
