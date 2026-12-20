# LLMOps on Azure: design

|                |                                                                                                                                                                          |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Scope**      | A fourth discipline, LLMOps: three GitHub Actions pipelines and three Terraform stacks on Azure (Startup, Scale-up, Enterprise), and their pages on the site            |
| **Builds on**  | The pipeline catalogue ([`catalog/pipelines/`](../../catalog/pipelines)), the IaC design ([`iac-design.md`](iac-design.md)) and the MLOps examples it extends            |
| **Date**       | 2026-12-19                                                                                                                                                               |
| **Status**     | Implemented: each tier shipped in its own pull request. Where the code differs from this design, §8.2–8.4 record it                                                     |

## 1. Goal

> "We have DevOps, DevSecOps, & MLOps, but that's not the same as LLMOps I imagine, should we add this to the portfolio ? something with Azure this time maybe"

The answer to the first half is **no, it is not the same**, and the difference is what these examples have to show. The answer to the second half is **yes, on Azure**: the catalogue so far deploys to Google Cloud and AWS, and Azure's Foundry, API Management and AI Search give LLMOps a complete, first-party toolchain.

### 1.1 What LLMOps adds to MLOps

MLOps (the existing examples) trains a model, versions data and weights, gates on metrics like accuracy, and watches for drift. An LLM application usually **trains nothing**. It calls a model someone else trained, and what the team owns and changes is different:

| Concern              | MLOps (existing examples)                               | LLMOps (this design)                                                                                                       |
| -------------------- | ------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| What changes         | Code, data, weights                                     | Code, **prompts**, retrieval data and the **model version behind an API**, which the provider can retire                  |
| What is versioned    | Datasets (DVC), models (MLflow)                         | Prompts as files in Git, evaluation datasets, the search index, the model deployment's name and version in Terraform      |
| Quality gate         | Deterministic metrics on a held-out set                 | **AI-judged** metrics (groundedness, relevance, coherence) on a golden dataset, plus safety evaluators; scores are noisy, so the gate compares against a baseline with a tolerance |
| Security             | Supply chain, model artefact integrity                  | Same, plus **prompt injection** (direct and indirect, through retrieved documents), harmful output, data leakage through answers |
| Cost                 | Training compute                                        | **Tokens**, per request and per consumer; a prompt change can double the bill                                             |
| Production signal    | Prediction drift                                        | Sampled production traces evaluated by the same judges; low scores feed the next golden dataset                           |
| Upgrade event        | Retraining                                              | **Model version upgrade**: the provider ships a new version; the whole evaluation suite runs again before traffic moves   |

These seven rows are the curriculum. Each tier below covers more of them, and each README says which rows it covers and which it leaves to the next tier.

## 2. Principles

1. **Same shape as the rest of the catalogue.** Each tier has a pipeline (`catalog/pipelines/llmops/<tier>`) and the stack it deploys to (`catalog/infrastructure/llmops/<tier>`). The stack's outputs are exactly the variables the pipeline reads, under the same names, and the stack replaces the pipeline README's "One-time setup" section ([IaC design §2.1](iac-design.md#2-principles)).
2. **Controls are justified by company size**, as in [`catalog/tiers.yaml`](../../catalog/tiers.yaml): an evaluation gate from day one, red teaming when the cost of a harmful answer reaches the newspapers.
3. **No keys anywhere.**
   - CI signs in to Azure with GitHub's OIDC token through `azure/login` and a federated credential on a user-assigned managed identity.
   - The application reaches the model and the search index with its own managed identity.
   - `local_auth_enabled = false` on the Foundry account and `local_authentication_enabled = false` on AI Search, so API keys cannot be used at all.
   - Where an Azure feature can only work with a key, the feature is left out and the reason is written down ([§6.6](#66-no-semantic-cache-by-default)), rather than putting a key in Terraform state.
4. **Generally available building blocks for anything that blocks a merge.** The gate's pass/fail logic is our own code on top of the GA `azure-ai-evaluation` SDK, not a preview action. Preview features may appear, marked as such, only where a failure cannot block delivery ([§6.3](#63-the-evaluation-gate-is-our-code-on-the-ga-sdk)).
5. **Evaluation is a test suite with a budget.** Datasets, thresholds and the judge model are versioned in the repository. Every gate states what it costs in tokens per run, and the pipeline enforces that budget.
6. **Honest status.** Like every example, these are _statically validated_. This repository runs no live model. What was checked, and what only a real subscription can show, is listed in [§7](#7-validation-in-this-repository) and in each README.

## 3. The six examples

### 3.1 Pipelines

| Pipeline               | The application                                                    | What the pipeline adds                                                                                                                                                                                                                                                                                                                |
| ---------------------- | ------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| LLMOps · Startup       | A small chat API (Python, FastAPI) answering from a fixed context  | Prompts as versioned files. Unit tests against a fake model client. An **evaluation gate** on pull requests: the PR's prompt runs over a golden dataset (about 40 rows), judged for groundedness, relevance and coherence, plus content-safety and indirect-attack evaluators; thresholds in `eval/thresholds.yaml`. Image built and deployed to Container Apps; a five-row smoke evaluation against the new revision |
| LLMOps · Scale-up      | A RAG assistant over a document set, with Azure AI Search          | Everything in Startup, plus: an **index pipeline** (chunk, embed, build a new versioned index, evaluate retrieval, then switch); **candidate against baseline**: the PR and `main` are evaluated on the same rows and the gate fails on a regression larger than the tolerance; staging, then production behind an approval, with a canary revision; per-consumer token limits and cost metrics through API Management; a **scheduled production evaluation** of sampled traces |
| LLMOps · Enterprise    | The same RAG assistant, private, for a regulated organisation      | Everything in Scale-up, plus: **red teaming** with PyRIT before every release and weekly; a **model-upgrade workflow** that evaluates a new model version side by side with the current one; a **model-risk approval** that sees the evaluation and red-team reports; a **closed loop** in which low-scoring production traces, redacted and reviewed, become pull requests to the golden dataset; content safety in the gateway in front of the model's own filters |

### 3.2 Stacks

| Stack                  | What it provisions (azurerm 5.16, azapi 2.14 only where azurerm has no resource)                                                                                                                                                                                                                                                                                    | Replaces              |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------- |
| LLMOps · Startup       | One resource group. A Foundry resource (`azurerm_cognitive_account`, `kind = "AIServices"`, `project_management_enabled = true`) and project (`azurerm_cognitive_account_project`); two model deployments (`azurerm_cognitive_deployment`): the application's and the **judge's**. Container Registry, Container Apps environment and app, pulling by managed identity. Log Analytics and Application Insights. A user-assigned identity with federated credentials for CI. A state storage account in `bootstrap/`. A resource-group budget | Startup §6            |
| LLMOps · Scale-up      | One root per environment (`staging`, `production`) plus `global`. Adds AI Search (`azurerm_search_service`, keyless, semantic ranker), an embeddings deployment, **API Management** (`StandardV2`) as the AI gateway with `llm-token-limit` and `llm-emit-token-metric` policies, a content filter policy on each deployment (`azurerm_cognitive_account_rai_policy`), and GitHub environments, reviewers and variables through `integrations/github` | Scale-up §6           |
| LLMOps · Enterprise    | A subscription per environment plus a shared one. Foundry, AI Search, Container Apps and Key Vault with public network access disabled and **private endpoints**; API Management with virtual network integration and the `llm-content-safety` policy backed by an Azure AI Content Safety resource; a subnet for **GitHub-hosted runners with Azure private networking**; Azure Policy assignments (deny public network access, require private endpoints) and Conftest on every plan; deployments pinned with `version_upgrade_option = "NoAutoUpgrade"` | Enterprise §6         |

The application, the stack and the evaluation all live in the pipeline example, so a reader sees the prompt, the dataset that judges it and the infrastructure that serves it in one place.

## 4. How the tiers differ

| Concern                     | Startup                                                                    | Scale-up                                                                                                    | Enterprise                                                                                                                                         |
| --------------------------- | -------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| Prompts                     | Files in `prompts/`, with an id and a version; the app logs both on every trace | Same; a prompt change is reviewed with its evaluation diff in the PR summary                                | Same; prompts are owned by a CODEOWNERS group that includes the model-risk reviewers                                                               |
| Evaluation dataset          | ~40 hand-written rows                                                      | ~150 rows, including retrieval cases and "the answer is not in the documents" cases                         | Several hundred rows, curated partly from production through the closed loop; a frozen **holdout** set the team never tunes against               |
| Gate                        | Absolute thresholds                                                        | Candidate against baseline, with a tolerance per metric; absolute floors stay                               | Same, plus a red-team attack-success-rate ceiling per risk category                                                                                |
| Judge                       | Its own deployment, pinned version                                         | Same                                                                                                        | Same; a judge change is itself a reviewed PR that re-baselines every metric                                                                        |
| Safety                      | Content-safety and indirect-attack evaluators in the gate                  | Same, plus content filters on every deployment                                                              | Same, plus `llm-content-safety` in API Management and PyRIT red teaming                                                                             |
| Environments                | One                                                                        | Staging and production, approval to production, canary revision                                             | Subscriptions per environment, ticketed production, model-risk approval                                                                             |
| Model version               | Pinned in Terraform                                                        | Pinned; upgrades are PRs                                                                                    | Pinned with `NoAutoUpgrade`; the model-upgrade workflow is the only path to a new version                                                           |
| Cost control                | Resource-group budget, token count printed per evaluation run              | Per-consumer token limits and token metrics in API Management                                               | Same, plus budgets per subscription and a hard token budget per pipeline run                                                                       |
| Production signal           | Application Insights traces                                                | Scheduled evaluation of sampled traces                                                                      | Same, feeding the closed loop                                                                                                                      |
| Network                     | Public endpoints, Entra ID only                                            | Same, the model reached only through API Management                                                         | Private endpoints only; CI runs on GitHub-hosted runners injected into an Azure subnet                                                             |

## 5. Toolchain

All versions were read from their primary sources on 2026-12-19. Actions are pinned to full commit SHAs, as the repository's tests already require for every catalogue workflow.

| Tool                                  | Version  | Source and note                                                                                                                                                                                |
| ------------------------------------- | -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Terraform                             | 1.17.3   | `releases.hashicorp.com`; the version every existing stack uses                                                                                                                                 |
| `hashicorp/azurerm`                   | 5.16.0   | Terraform Registry, published 2026-12-03. Every resource named in §3.2 was checked in `terraform providers schema -json` for this version                                                       |
| `Azure/azapi`                         | 2.14.0   | Terraform Registry, 2026-11-17. Only for properties azurerm does not expose; each use is justified in the README                                                                                |
| `integrations/github`                 | 6.13.0   | As in the existing stacks                                                                                                                                                                       |
| TFLint `azurerm` ruleset              | 0.33.0   | Latest tag of `terraform-linters/tflint-ruleset-azurerm`; added to [`scripts/install-iac-tools.sh`](../../scripts/install-iac-tools.sh) with its checksum                                       |
| `azure-ai-evaluation`                 | 1.18.12  | PyPI, 2026-11-12, "Production/Stable". Evaluators used: `GroundednessEvaluator`, `RelevanceEvaluator`, `CoherenceEvaluator`, `RetrievalEvaluator`, `ContentSafetyEvaluator`, `IndirectAttackEvaluator` (all exported by this version) |
| `azure-ai-projects`                   | 2.12.1   | PyPI, 2026-12-16; uploads evaluation results to the Foundry project so they can be browsed there                                                                                               |
| `openai`                              | 3.74.1   | PyPI; the application's model client, against the Foundry endpoint with an Entra ID token                                                                                                      |
| `azure-identity`                      | 1.27.1   | PyPI                                                                                                                                                                                            |
| `azure-search-documents`              | 12.1.0   | PyPI; index build and queries                                                                                                                                                                   |
| `pyrit`                               | 1.2.1    | PyPI, 2026-11-16; Enterprise red teaming ([§6.5](#65-red-teaming-with-pyrit-directly))                                                                                                          |
| `agent-framework`                     | 1.29.0   | PyPI, 2026-12-18, "Production/Stable". Named in the READMEs as Prompt flow's successor; not needed by these applications ([§6.4](#64-no-prompt-flow-no-orchestration-framework))               |
| promptfoo                             | 0.128.0  | npm. Considered and not used (§6.3). The PyPI package of the same name, 0.2.0, is unrelated                                                                                                    |
| `azure/login`                         | v3.1.0   | `053f7285eb20bf5469ef084617b0b24d3cec53fc`                                                                                                                                                      |
| `azure/container-apps-deploy-action`  | v2       | `8dff69dac3367c32ceb2690d8f13adbeab462703`                                                                                                                                                      |
| `actions/checkout`                    | v7.0.1   | `3d3c42e5aac5ba805825da76410c181273ba90b1`                                                                                                                                                      |
| `astral-sh/setup-uv`                  | v10.4.2  | `36300bab3f61b84e19f32b6bd26b7897f3c7e951`                                                                                                                                                      |
| `hashicorp/setup-terraform`           | v4.0.1   | `dfe3c3f87815947d99a8997f908cb6525fc44e9e`                                                                                                                                                      |

The model names and versions are **variables**, not part of this design: which models a region offers, and in which deployment type (`GlobalStandard`, `DataZoneStandard`, …), changes faster than this document. Each README shows the `az cognitiveservices account list-models` command that answers it on the day.

## 6. Decisions

### 6.1 Azure, and the Foundry resource model

The catalogue has no Azure example yet, and Azure is where many organisations buy their LLM capacity.

azurerm 5.16 offers two ways to create a Foundry project:

| Option | Resources | Chosen? |
|---|---|---|
| **Foundry resource and project** | `azurerm_cognitive_account` (`kind = "AIServices"`, `project_management_enabled = true`, a managed identity and a custom subdomain, as the provider documentation requires) and `azurerm_cognitive_account_project` | **Yes.** One resource holds the models, the project and the content filters. No storage account or Key Vault is required |
| Hub-based project | `azurerm_ai_foundry`, which requires `key_vault_id` and `storage_account_id`, built on a Machine Learning workspace | No. Three more resources to secure, for features (training, prompt flow) these applications do not use |

### 6.2 A separate judge deployment

The evaluators call a model to score answers. If the judge were the same deployment as the application, upgrading the application's model would silently change the ruler and the thing being measured at the same time. The judge therefore has its own deployment and pinned version. Changing it is a reviewed pull request that re-runs the baseline, so scores before and after stay comparable.

### 6.3 The evaluation gate is our code on the GA SDK

| Option | Status | Verdict |
|---|---|---|
| `azure-ai-evaluation` called from a small script that applies `eval/thresholds.yaml` and fails the job | SDK GA ("Production/Stable", 1.18.12) | **Chosen**. The thresholds, the comparison with the baseline and the job summary are ordinary, unit-tested Python |
| `microsoft/ai-agent-evals` GitHub Action | Only `v1-beta`, `v2-beta` and `v3-beta` tags | Not for a merge gate. Named in the README as the option to watch |
| promptfoo | Mature, provider-neutral | A good choice outside Azure. Here it would duplicate the Foundry evaluators and their safety service; the README says when to prefer it |

Two properties of AI-judged scores shape the gate.

- **Scores are noisy.** From Scale-up, the gate compares the candidate with the baseline on the same rows and fails only beyond a tolerance per metric. Absolute floors catch slow drift that no single comparison would.
- **Evaluations cost tokens.** Every run prints its token count. Fork pull requests get no OIDC token, so they skip the live evaluation, and the job says so instead of passing silently.

### 6.4 No Prompt flow, no orchestration framework

Prompt flow retires on **20 April 2027** (Azure update AZ502936), and Microsoft points to the Microsoft Agent Framework as its successor. These applications are one retrieval call and one chat call. Their prompts are plain files rendered by the application, so the evaluation can call exactly the code that serves users. The READMEs name the Agent Framework (`agent-framework` 1.29.0, GA) as the step to take when the application grows tools or multiple agents, and the evaluators already cover that case (`ToolCallAccuracyEvaluator`, `TaskAdherenceEvaluator`, `IntentResolutionEvaluator`).

### 6.5 Red teaming with PyRIT directly

`azure-ai-evaluation` 1.18.12 ships a `RedTeam` class, the Foundry AI Red Teaming Agent. In this version the class is marked `@experimental`, and its `redteam` extra pins `pyrit==0.11.0`, while PyRIT itself is at 1.2.1.

- **Chosen:** PyRIT 1.2.1 in its own environment, with the attack strategies and scorers listed in the README. Our own script turns the attack success rate per risk category into a pass or fail.
- **Not chosen for the gate:** `RedTeam`, because it is experimental and holds PyRIT a major version behind. The README shows how to run it as a report beside the gate.

### 6.6 No semantic cache by default

API Management's semantic cache needs Azure Managed Redis with RediSearch, configured as an external cache. Microsoft's documentation states that API Management connects to it with a **connection string**: access-key authentication must be enabled, and Entra ID is not supported for this link. In azurerm, `azurerm_api_management_redis_cache` takes that string as a required, non-write-only argument, so the key would land in Terraform state.

A shared cache in a RAG system with per-user documents can also serve one user's answer to another, unless every lookup is partitioned with `vary-by`. Enterprise therefore ships without it. The README shows how to add it safely, with the key set outside Terraform and lookups partitioned by user.

### 6.7 Private networking at Enterprise, and where CI runs

With public network access disabled, GitHub's standard hosted runners cannot reach the model, the search index or the registry. Evaluations, index builds and smoke tests all need those data planes.

| Option | Verdict |
|---|---|
| **GitHub-hosted runners with Azure private networking**: the runners' network interfaces are injected into a subnet the stack creates | **Chosen**. No runner fleet to patch, and the same OIDC identities as at the lower tiers. It requires a GitHub plan that offers the feature, which the README states up front |
| Self-hosted runners in the VNet | More infrastructure to patch, as discussed in [IaC design §6.8](iac-design.md#68-devops--enterprise-managed-argo-cd-on-private-clusters) |
| Opening the data planes to GitHub's IP ranges | Undoes the private design |

### 6.8 Production traces are personal data

Scale-up evaluates sampled production traces, and Enterprise turns low-scoring ones into dataset rows. Traces contain what users typed. The design therefore requires:

- a retention period on the Log Analytics workspace;
- sampling, not every trace;
- a redaction step before any trace leaves production;
- a human review of every dataset pull request, which the closed loop opens and never merges.

The READMEs state these as obligations for the team, not as features the pipeline can guarantee.

### 6.9 OIDC subjects and federated credentials

Entra ID matches a federated credential's `subject` **exactly**. The stacks therefore build the subjects the way the AWS stacks do ([IaC design §6.3](iac-design.md#63-oidc-trust-bound-to-immutable-identifiers)): from names **and** IDs, with an `oidc_subject_format` input for `immutable` (the default) or `legacy`. Every federated credential is bound to a GitHub **environment** (`…:environment:production`), not to a branch, so the environment's reviewers are part of the trust. Entra ID caps a managed identity at 20 federated credentials, which leaves ample room for one per environment and workflow role.

## 7. Validation in this repository

Everything the existing examples run applies unchanged:

| Check | Notes |
|---|---|
| actionlint, ShellCheck, zizmor | On every workflow |
| `terraform fmt`, `validate` | Against the azurerm 5.16.0 schemas |
| TFLint | With the `azurerm` ruleset added |
| Trivy and Checkov | Misconfiguration scanning |
| `terraform test` with mock providers | Keyless settings, network flags, `NoAutoUpgrade`, federated subjects, outputs |
| Conftest | At Enterprise |

The LLM-specific code is tested without a model:

| What                                           | How                                                                                                       |
| ---------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| The application                                | pytest with a fake model client and a fake search client                                                  |
| The gate logic (thresholds, baseline, tolerance, budget) | pytest on recorded evaluator outputs, including the edge cases: missing rows, a metric absent, a tie at the threshold |
| Prompts                                        | Every prompt file parses, has an id and a version, and is referenced by the application                   |
| Datasets                                       | Every row validates against its schema; the holdout set is not imported by any tuning script              |

**Not validated:** no evaluation runs against a live model here, so actual scores, judge latency, token costs, regional model availability and quotas, and content-filter behaviour only show up in a real subscription. Each README lists what to check on the first run.

## 8. Site

| Element             | Change                                                                                                                                                                                                       |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Disciplines         | `llmops` added to `DISCIPLINES` in [`app/catalog/ids.ts`](../../app/catalog/ids.ts), with its description in English and French; the catalogue and infrastructure indexes show four rows                     |
| Switcher            | The rail's grid becomes 4 × 3; unpublished cells stay dashed and inert, as for stacks today                                                                                                                  |
| Publication         | Each tier ships its pipeline and its stack together, so a published pipeline never links to a missing stack; `INFRA_STACKS.llmops` grows tier by tier                                                       |
| Cards               | The `why` and `summary` fields follow the existing word limits in both languages                                                                                                                             |
| Tests               | Tests that assume three disciplines are updated to read `DISCIPLINES`, so adding a fifth one later needs no test change                                                                                       |

### 8.1 Delivery plan

| Pull request | Content |
|---|---|
| 1 | This design document |
| 2 | Site support for a fourth discipline, plus LLMOps · Startup (pipeline and stack) |
| 3 | LLMOps · Scale-up |
| 4 | LLMOps · Enterprise |

Each pull request passes `npm run verify`, the catalogue linters and the IaC checks before review.

### 8.2 Startup: where the implementation differs from this design

Recorded here rather than silently changed above, so the design and the code can be compared.

| Design | Implemented | Why |
|---|---|---|
| Application Insights next to Log Analytics (§3.2) | Log Analytics only | The service writes one structured log line per answer to stdout and has no telemetry SDK; an Application Insights resource would sit unused |
| `azure/container-apps-deploy-action` (§5) | The Azure CLI (`az containerapp update`, `revision label`, `ingress traffic set`) | The release follows Microsoft's documented blue-green pattern for Container Apps: pin the current revision, create the new one with no traffic, test it on a label address, then move the traffic. The action does not expose these steps |
| Every federated credential bound to a GitHub environment (§6.9) | Startup: `pull_request` for plans and evaluation, `ref:refs/heads/main` for the release build and the evaluation on `main`, `environment:infrastructure` for applies and `environment:production` for promotion | The evaluation must run on every pull request, which has no environment. A job that declares an environment gets an `environment:` subject, so the release's two halves need one of each. Nothing that changes Azure trusts `pull_request` (tested) |
| A user-assigned identity for CI (§3.2) | Four: `tf-plan`, `tf-apply`, `eval`, `deploy`; plus the runtime identity | Least privilege per job, as the AWS and Google stacks already do |
| Model names left open (§5) | Defaults `gpt-5-mini` `2025-08-07` (assistant) and `gpt-5.1` `2025-11-13` (judge), both variables | `gpt-4.1` was already deprecated in Microsoft's retirement schedule on 2026-12-19; both defaults are reasoning models, so the prompt file carries a `reasoning_effort` and the judge runs with the evaluation SDK's `is_reasoning_model` |
| Endpoint protection unspecified | Container Apps' built-in Entra ID authentication (azapi `authConfigs@2026-07-01`), and an Entra ID application whose app role is required | An unauthenticated LLM endpoint is a metered model anyone can call; no secret is needed to validate tokens |

### 8.3 Scale-up: where the implementation differs from this design

Same purpose as §8.2.

| Design | Implemented | Why |
|---|---|---|
| A `global` root next to `staging` and `production` (§3.2), with GitHub environments, reviewers and variables through `integrations/github` | No `global` root. The GitHub settings, the shared registry and the identities are in the **bootstrap**, applied by an administrator | The GitHub environments, their branch rules and reviewers *are* the access control: each federated credential trusts one environment. A root applied by CI would need an identity (and a GitHub App key) able to loosen its own gate. Every value the bootstrap writes is known before the environments exist, because one naming module derives every name and address |
| Index pipeline: build a new versioned index, evaluate, "then switch" (§3.1) | No switch. The index name is a hash of the documents and the index settings, and each revision is pinned to one through its `SEARCH_INDEX` setting. Unused indexes are pruned after each canary, keeping every index an active revision reads | An alias switch moves every revision at once, so rolling back the code would keep the new index. A pinned name moves, and rolls back, with the revision. Azure AI Search's index aliases are GA in `azure-search-documents` 12.1.0; they were considered and not needed |
| Retrieval evaluated (§3.1), method open | Azure's `DocumentRetrievalEvaluator` (deterministic, no tokens) on 108 rows labelled with the section that answers them; its own gate before any answer | Exact and repeatable, and a regression is named for what it is. The LLM-based retrieval evaluator would add cost and noise to the one measurement that can be exact |
| "Every federated credential bound to a GitHub environment" (§6.9) | Done, including pull requests: plans use `infra-plan`, evaluations `evaluation`, both open to any branch and read-only or staging-only; everything that changes Azure or production uses an environment restricted to `main` | Unlike Startup (§8.2), a job's environment can be declared on pull requests too; the identities a pull request can reach have no write on any app, the registry or production (tested) |
| API Management `StandardV2` (§3.2) | Basic v2 in staging, Standard v2 in production | Both v2 tiers support `llm-token-limit` and `llm-emit-token-metric`; staging serves only the pipeline and does not need the SLA |
| Approval to production (§4) | Two approvals in production: one to create the candidate revision, one to give it traffic after its canary passed | The second approval is given on the production canary's report |
| Model reached only through API Management (§4) | Every call to a model *deployment* goes through the gateway; the app has no Foundry role at all. The CI identity keeps **Foundry User** on the project | The safety evaluators are a Foundry project service, not an OpenAI-shaped API the gateway's policies understand. Foundry User carries data actions on Foundry, so the CI identity could call deployments directly; the pipeline's token ceilings bound it, and only the evaluation environments can use it. Stated in both READMEs |
| Gateway authentication unspecified | Keyless: `validate-azure-ad-token` against a list of client applications, token limits per client application; no subscription keys | Microsoft presents token validation as defence in depth, not a replacement for keys. Here every caller is an Azure workload with a managed identity, and a key would be the only secret in the system. The cost: callers are told apart by client application, not by a per-team key |
| A content filter on each deployment (§3.2) | A custom filter on `chat`, every setting stated; `judge` on `Microsoft.DefaultV2`; none on `embedding` | The judge must read harmful answers to score them; the filter applies to completions, not embeddings |
| Production signal: scheduled evaluation of sampled traces (§4) | Traces sampled (2 % in production, none in staging), redacted in the service before they are written, kept 30 days, read from the `ContainerAppConsoleLogs` table; scored daily; a failure notifies, nothing rolls back | §6.8's obligations, implemented where code can implement them; redaction is pattern-based and the READMEs say what it misses |
| Container Apps logs to Log Analytics through the `log-analytics` destination | `logs_destination = "azure-monitor"` and a diagnostic setting into the resource-specific tables | Microsoft's migration guide: the `log-analytics` destination writes with the workspace's shared key through the HTTP Data Collector API, whose support ended on 14 September 2026, and the workspaces here have local authentication off. The Startup stack now does the same |
| Terraform owns the container app | The release script owns each revision's image and settings after the first apply (`ignore_changes`); Terraform owns the rest | A release is a revision: image, index and settings must move and roll back together |
| One state container (as at Startup) | One container per root: `tfstate`, `tfstate-staging`, `tfstate-production` | One role per container keeps staging's apply identity out of production's state |

### 8.4 Enterprise: where the implementation differs from this design

Same purpose as §8.2.

| Design | Implemented | Why |
|---|---|---|
| `llm-content-safety` in API Management (§3.2, §4) | Two `send-request` calls from the gateway policy to Content Safety, signed in with `authentication-managed-identity`: Prompt Shields on the question (user prompt) and the retrieved sources (a document), the four harm categories on the whole message. Fails closed (503) if Content Safety does not answer | `llm-content-safety` reaches Content Safety through an API Management backend whose credentials must be a managed identity. Neither azurerm 5.16 nor any API Management schema in azapi 2.14 can set one on a backend, and keys are off. `send-request` is GA and makes the same two calls. The cost: the policy finds the question and the sources by the prompt's markers, which the pipeline's tests pin |
| Key Vault with public network access disabled and a private endpoint (§3.2) | No Key Vault | Nothing in the stack is a secret: every identity is managed, every service keyless, the gateway needs no subscription key. A vault with nothing in it is one more resource to secure |
| Azure Policy: deny public network access, require private endpoints (§3.2) | Built-in definitions with the Deny effect: AI Services and Search public access, AI Services and Search keys, Container Apps outside a network (each environment's subscription); registries with public access (shared subscription) | The built-ins refuse the public setting itself, which leaves a private endpoint as the only way in. Conftest checks the rest on every plan |
| Every data plane private | All but the logs and the state. Log Analytics and Application Insights ingest on their public endpoints (Entra ID only). The state account is public with Entra ID only, shared keys and SAS off, every access logged | Private ingestion needs an Azure Monitor Private Link Scope, whose DNS zones are global to every network that uses them: it belongs to a hub network this stack does not own. Terraform talks only to Azure Resource Manager and the state, so its jobs run on standard runners, from which the state must stay reachable |
| The gateway private from creation | Its public endpoint is on for a new environment's first apply and turned off by the second | Azure refuses to create an API Management Standard v2 instance with public network access disabled; it accepts the change once the private endpoint exists. Conftest warns while it is on |
| A subnet for GitHub-hosted runners (§3.2, §6.7) | The subnet, its security group, a NAT gateway with a static address and the `GitHub.Network/networkSettings` resource in Terraform. The GitHub network configuration and the runner groups are created by an organisation owner | The GitHub provider 6.13 has no resource for a hosted network configuration, and its runner group resource cannot attach one |
| Subscriptions per environment, **ticketed production** (§4) | Three subscriptions (shared, staging, production). Production is gated by two GitHub environments with reviewers, `model-risk` and `production`, neither bypassable by an administrator. No ticket check | A ticket check needs a change system to ask. GitHub's custom deployment protection rules are where it goes; both READMEs say so |
| Budgets per subscription (§4) | A budget alert on each environment's resource group, the gateway's monthly token limits per caller, and a hard token budget per pipeline run | The environment group holds every usage-priced resource. The network group (NAT gateway, its address, DNS zones, the registry's endpoint) costs a fixed amount and has no alert |
| Evaluation dataset of several hundred rows (§4) | 153 rows, as at Scale-up, plus a frozen holdout of 60 rows owned by model risk; the closed loop proposes more from production | Every row is checked by hand against nine documents; more rows from the same documents would add cost, not coverage. The holdout is what the larger set was meant to protect |
| The README shows how to run `RedTeam` as a report beside the gate (§6.5), and how to add the semantic cache safely (§6.6) | Neither is shown | Both would document a path the example neither runs nor tests. §6.5 and §6.6 give the reasons; the pipeline README explains why PyRIT is used directly |
| Content safety in the gateway in front of the model's own filters (§3.1) | As designed; the harm check reads the whole message, not only the question | A test showed that faking the question marker could move text out of a question-only harm check. Reading the whole message closes that gap |

## Sources

Read on 2026-12-19 unless stated.

- **Terraform AzureRM provider 5.16.0:**
  - `terraform providers schema -json`, for the resources and attributes named in §3.2 and §6;
  - documentation at tag `v5.16.0` of [`hashicorp/terraform-provider-azurerm`](https://github.com/hashicorp/terraform-provider-azurerm): `cognitive_account_project` (requirements for projects) and `cognitive_deployment` (`version_upgrade_option`, SKU names).
- **Microsoft Learn**, read from [`MicrosoftDocs/azure-docs`](https://github.com/MicrosoftDocs/azure-docs), `articles/api-management/`:
  - [Limit LLM API token usage](https://learn.microsoft.com/azure/api-management/llm-token-limit-policy) (updated 2026-04-01; not on the Consumption tier);
  - [Enforce content safety checks on LLM requests](https://learn.microsoft.com/azure/api-management/llm-content-safety-policy) (2026-08-18; same tiers; requires an Azure AI Content Safety resource);
  - [Emit metrics for consumption of LLM tokens](https://learn.microsoft.com/azure/api-management/llm-emit-token-metric-policy) (2026-09-15; all tiers);
  - [Get cached responses of LLM API requests](https://learn.microsoft.com/azure/api-management/llm-semantic-cache-lookup-policy) (2026-08-18) and [Enable semantic caching for LLM APIs](https://learn.microsoft.com/azure/api-management/azure-openai-enable-semantic-caching) (2026-08-24; Azure Managed Redis with RediSearch);
  - [Use an external Redis-compatible cache](https://learn.microsoft.com/azure/api-management/api-management-howto-cache-external) (connection string; no Entra ID to Azure Managed Redis).
- **Microsoft, Azure updates:** retirement of Prompt flow on 20 April 2027 (AZ502936), and the Microsoft Agent Framework as its successor.
- **PyPI:**
  - [`azure-ai-evaluation` 1.18.12](https://pypi.org/project/azure-ai-evaluation/1.18.12/): wheel metadata (classifier, `redteam` extra pinning `pyrit==0.11.0`), `__init__.py` exports, and `red_team/_red_team.py` (`@experimental`);
  - [`azure-ai-projects`](https://pypi.org/project/azure-ai-projects/), [`agent-framework`](https://pypi.org/project/agent-framework/) (wheel metadata: GA, Python ≥ 3.11), [`pyrit`](https://pypi.org/project/pyrit/), [`openai`](https://pypi.org/project/openai/), [`azure-identity`](https://pypi.org/project/azure-identity/), [`azure-search-documents`](https://pypi.org/project/azure-search-documents/).
- **npm:** [`promptfoo`](https://www.npmjs.com/package/promptfoo).
- **Git tags**, read with `git ls-remote`:
  - [`microsoft/ai-agent-evals`](https://github.com/microsoft/ai-agent-evals) (beta tags only);
  - [`Azure/login`](https://github.com/Azure/login), [`Azure/container-apps-deploy-action`](https://github.com/Azure/container-apps-deploy-action), [`actions/checkout`](https://github.com/actions/checkout), [`astral-sh/setup-uv`](https://github.com/astral-sh/setup-uv), [`hashicorp/setup-terraform`](https://github.com/hashicorp/setup-terraform);
  - [`terraform-linters/tflint-ruleset-azurerm`](https://github.com/terraform-linters/tflint-ruleset-azurerm).
- **HashiCorp:** [`releases.hashicorp.com`](https://releases.hashicorp.com/terraform/) for Terraform 1.17.3, and the Terraform Registry for azurerm and azapi.
- **GitHub:** [OpenID Connect reference: immutable subject claims](https://docs.github.com/en/actions/reference/security/oidc#immutable-subject-claims) (as cited in the IaC design).
