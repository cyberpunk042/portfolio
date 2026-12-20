# LLMOps · Scale-up: staging and production for a RAG assistant on Azure, keyless, as code

**What this is.** The Terraform code that creates everything the [LLMOps · Scale-up pipeline](../../../pipelines/llmops/scaleup/README.md) needs on Azure, twice: once for staging, once for production. Each environment has:
- Azure AI Search for the document indexes;
- a Microsoft Foundry resource with three pinned model deployments (assistant, embeddings, judge), and a content filter written out in full;
- Azure API Management as the only route to those models, with token limits per caller;
- the container service that answers users, behind Entra ID sign-in;
- logs, token metrics and a budget alert.

A bootstrap, applied once by an administrator, creates what both environments share: the identities, the registry and the Terraform state. It also writes the repository's GitHub settings, which are the access control itself: the GitHub environments, their reviewers, their variables, and the ruleset on `main`.

**The problem it solves.** With two environments and a team, the hard part is keeping them apart, and keeping them alike:
- An identity trusted from "any run on `main`" can deploy production from a job that was only meant to evaluate.
- A staging apply that can write production's state can break production.
- When the GitHub reviewers and branch rules that guard production are set by hand, anyone with admin rights can quietly loosen them.
- An assistant that calls models directly has no per-caller limit, no usage record and no single place to revoke it.
- Staging drifts from production, so a release that passed staging proves little.

Here both environments come from one module, and each GitHub environment unlocks exactly one identity. The settings that decide who can deploy are applied by an administrator, out of reach of every pipeline identity.

**How it works**, in three steps:

1. **Bootstrap, once, by an administrator** ([`infra/bootstrap`](./infra/bootstrap/main.tf)):
   - the state: one container per root;
   - four resource groups;
   - seven pipeline identities, each trusted from **one** GitHub environment, and two runtime identities;
   - the shared registry;
   - one Entra ID application per environment for the assistant's API;
   - the seven GitHub environments with their branch rules and reviewers, every variable both workflows read, and the ruleset on `main`.
2. **Staging, then production, from `main`** ([`infra/environments/*`](./infra/environments/staging/main.tf), calling [`infra/modules/environment`](./infra/modules/environment/main.tf)):
   - a pull request plans both;
   - a merge applies staging, then production after a reviewer has read production's plan.

   What is applied is the saved plan file that was reviewed.
3. **Nothing to copy by hand.** Every name and address comes from one naming module. The bootstrap therefore writes each GitHub variable with the same value the environment will create, before it exists.

**What you need:** an Azure subscription with quota for three models, Azure AI Search with the semantic ranker, and API Management v2 in one region; an administrator who can grant roles and register applications in Entra ID, and who administers the GitHub repository, once (§6). **What you get:**
- No key, password, client secret or GitHub App key anywhere.
- Staging and production apart: separate resource groups, state containers, identities and API applications.
- Every model call metered per caller, and refused above its limit.
- Model versions and content-filter settings that change only through a pull request.
- Production changes that wait for a reviewer who did not start the run, and cannot be pushed through by an administrator either.

> **Size:** 15–100 engineers, one subscription, one region, two environments, a few LLM features.
> **Goal:** two identical, isolated environments for an LLM product, where **who can deploy is itself code** and **every model call is metered**.
> **Platform:** Terraform 1.17 · azurerm 5.16 · azuread 3.10 · azapi 2.14 (one resource) · GitHub provider 6.13 · Azure, with state in Azure Storage.

### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your team | §1, then §9 |
| See what is created, and where | §2, §3.1–3.4 |
| Understand the gateway, the models, the content filter and the app | §3.5–3.8 |
| Know which identity can do what, and from where | §4 |
| Set it up | §5, then §6 |
| Set it up in your accounts, in order, with every value and the command that gives it | [The tutorial](./TUTORIAL.md) |
| Change a model, a limit, a reviewer; add a client | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| IaC (infrastructure as code), Terraform | Describing cloud resources in files that are reviewed, versioned and applied by a tool. Terraform is that tool: it compares the files with what exists and makes the difference. |
| State, backend, saved plan | Terraform's record of what it manages, kept here in Azure Storage and locked during a change. A saved plan is the exact set of changes Terraform printed; applying it changes nothing else, and Terraform refuses it if the state moved since. |
| Root, module, bootstrap | A root is a folder Terraform applies on its own (here: the bootstrap, staging and production). A module is shared code the roots call. The bootstrap creates what the others need, and is applied by an administrator. |
| Provider: azurerm, azuread, azapi, github | The plugins Terraform uses to talk to Azure (azurerm), to Entra ID (azuread), to Azure APIs azurerm does not cover yet (azapi), and to GitHub (github). |
| LLM (large language model), LLMOps, RAG (retrieval-augmented generation) | LLM: a model that generates text from instructions. LLMOps: running LLM features like any other software, with versioned prompts, evaluation gates and releases. RAG: searching documents for the passages relevant to a question and giving only those to the model. |
| CI (continuous integration), CLI (command-line interface) | CI: checking and shipping every change automatically. CLI: here the Azure CLI, `az`. |
| Microsoft Foundry, project, deployment | Azure's service for hosting models (resource kind `AIServices`). A project groups evaluations; the safety evaluators run in it. A deployment is one model at one fixed version, under a name the code uses: `chat`, `embedding`, `judge`. |
| Content filter (RAI policy) | Foundry's filter on prompts and completions. RAI (responsible AI) policy is its name in Azure's API. |
| Azure AI Search, semantic ranker | The search service that stores the document chunks and their vectors; the semantic ranker re-orders results with a language model. |
| Azure API Management (APIM), policy, v2 tier | A managed API gateway; a policy is the XML (extensible markup language) program it runs on every request. Only the v2 tiers (Basic v2, Standard v2) support the LLM policies used here. |
| Application Insights, Log Analytics | Azure's application telemetry service, and the log store behind it. |
| Azure Container Apps, revision | A service that runs containers without managing servers. Each release is a new revision; traffic can be split between revisions. |
| ACR (Azure Container Registry) | Azure's registry for container images, shared by both environments. |
| Entra ID, app registration, app role | Microsoft's identity service. An app registration represents one environment's API; an app role (`Assistant.Ask`) is the permission a client must be assigned to get a token for it. |
| Managed identity, federated credential | An identity with no password. A federated credential lets a managed identity accept GitHub's sign-in for one exact subject. |
| OIDC (OpenID Connect), subject | GitHub proves which repository and GitHub environment a run comes from with a short-lived OIDC token; its subject (`sub`) names them. Entra ID exchanges a token with the expected subject for an Azure token. |
| GitHub environment, ruleset | A GitHub environment is a named gate with rules: which branches may use it, who must approve. A ruleset protects a branch: here, review and passing checks before anything merges into `main`. |
| RBAC (role-based access control), ABAC (attribute-based access control) condition | RBAC: a role granted to an identity on one scope. An ABAC condition narrows a role further, here to "only these roles may be assigned". |
| GUID (globally unique identifier), URI (uniform resource identifier) | A GUID is the fixed ID of a built-in role, a tenant or a client application. An API's URI, `api://<client ID>`, names it in token requests. |
| SKU (stock keeping unit), SLA (service-level agreement) | Azure's name for a tier or deployment type, such as `GlobalStandard`; and the availability Microsoft commits to for a tier. |
| SAS (shared access signature), GZRS (geo-zone-redundant storage) | A signed storage URL that grants access without Entra ID, switched off here; and storage copied across three zones and to a second region. |
| TFLint, Trivy | A Terraform linter (with Azure rules) and a misconfiguration scanner. Accepted Trivy findings are inline comments with their reason. |

---

## 1. Who this is for

| You are… | This tier fits when… | Move up when… |
|---|---|---|
| A team whose LLM assistant now needs staging and production | One subscription, one region; public endpoints protected by Entra ID are acceptable | Your security policy requires private networking, customer-managed keys, or a subscription per environment (→ Enterprise) |
| A team that set up GitHub environments and reviewers by hand | You want who-can-deploy to be reviewed, versioned and impossible to loosen quietly | Several repositories or teams share the platform (→ Enterprise) |
| A team calling Azure OpenAI directly from several places | You want one door to the models, with limits and usage per caller | You need per-user limits, chargeback per team, or a semantic cache |

---

## 2. Infrastructure at a glance

```mermaid
flowchart TB
  subgraph GH[GitHub · environments set by the bootstrap]
    IP[infra-plan<br/>any branch]
    IS[infra-staging<br/>main]
    IPR[infra-production<br/>main · reviewers]
    EV[evaluation<br/>any branch]
    ST[staging<br/>main]
    EP[evaluation-production<br/>main]
    PR[production<br/>main · reviewers]
  end
  subgraph SH[rg-assistant-shared · administrators only]
    IDS[9 identities]
    CR[(registry)]
  end
  subgraph ENV[rg-assistant-staging · rg-assistant-production · same module]
    APIM[API Management<br/>token check · limits · metrics]
    F[Foundry · keys off<br/>chat · embedding · judge]
    S[AI Search · keys off]
    APP[container app<br/>Entra ID sign-in]
    L[(Log Analytics<br/>Application Insights)]
  end
  IP -->|tf-plan · Reader| ENV
  IS & IPR -->|tf-apply-env · Contributor + bounded role admin| ENV
  EV & EP -->|ci-env| APIM & S & APP
  ST & PR -->|deploy-env| APP
  ST -->|AcrPush| CR
  APP -->|runtime-env| APIM & S
  APIM -->|its own identity · OpenAI User| F
  APP --> L
  APIM --> L
```

| Root | Applied by | Contains |
|---|---|---|
| `infra/bootstrap` | An administrator, by hand (§6.2) | State storage (imported) and its three containers; resource groups `shared`, `staging`, `production`; resource provider registrations; 7 pipeline identities, their federated credentials and group-level roles; 2 runtime identities; the registry; 2 API applications; the GitHub environments, variables and ruleset |
| `infra/environments/staging` | tf-apply-staging, from `main` | One call of `modules/environment`, sized for staging |
| `infra/environments/production` | tf-apply-production, from `main`, after a reviewer | The same module, sized for production |

---

## 3. Resource walkthrough

### 3.1 `infra/modules/naming`: every name, from two inputs

`name` (default `assistant`) and `unique_suffix` give every resource name and address, such as `apim-assistant-production-k3x9` and `https://apim-assistant-production-k3x9.azure-api.net/llm`. The bootstrap and both environments call it. A GitHub variable written by the bootstrap and the resource created later by an environment therefore agree by construction, and both environments' tests check it.

### 3.2 `infra/bootstrap`: what nobody else may change

| File | Creates | Why here |
|---|---|---|
| [`state.tf`](./infra/bootstrap/state.tf) | The state account (adopted with `import`), containers `tfstate` (bootstrap), `tfstate-staging`, `tfstate-production`, a delete lock | One container per root lets one role per container keep staging's identity out of production's state |
| [`audit.tf`](./infra/bootstrap/audit.tf) | The state's access logs: every read, write and delete on its blobs, through an Azure Monitor diagnostic setting, into the `StorageBlobLogs` table of workspace `log-<name>-tfstate` (90 days by default, `state_log_retention_days`); Entra ID only; a delete lock | In the state group, where only administrators write: the identities that read and write the state can read these logs (tf-plan has Reader there) but cannot change or delete them |
| [`main.tf`](./infra/bootstrap/main.tf) | Resource groups; the 9 identities; one federated credential per pipeline identity | Identities live in `shared`, where the apply identities have only Reader, so none can change its own trust |
| [`iam.tf`](./infra/bootstrap/iam.tf) | Group- and state-level roles (§4) | The apply identities cannot grant these |
| [`registry.tf`](./infra/bootstrap/registry.tf) | ACR Basic, admin user and anonymous pull off; AcrPush for deploy-staging, AcrPull for each runtime identity | Built once in staging, pulled by digest in both |
| [`api.tf`](./infra/bootstrap/api.tf) | One Entra ID application per environment, with the `Assistant.Ask` app role, assignment required; the role assigned to that environment's CI identity | Creating applications needs Entra ID rights no pipeline identity has |
| [`github.tf`](./infra/bootstrap/github.tf) | 7 GitHub environments, their branch rules and reviewers; repository and environment variables; the `main` ruleset | These settings decide who can become which identity: they must be out of reach of those identities |
| [`services.tf`](./infra/bootstrap/services.tf) | Resource provider registrations | Subscription-level: no pipeline identity has rights there |

### 3.3 `infra/modules/environment`: one environment

| File | Creates | Settings that matter |
|---|---|---|
| [`foundry.tf`](./infra/modules/environment/foundry.tf) | Foundry resource and project; deployments `chat`, `embedding`, `judge`; content filter `assistant` | Keys off; every version pinned with `NoAutoUpgrade`; the filter on `chat` only (§3.6) |
| [`search.tf`](./infra/modules/environment/search.tf) | Azure AI Search | Keys off (`local_authentication_enabled = false`); semantic ranker on; replicas per environment |
| [`gateway.tf`](./infra/modules/environment/gateway.tf), [`policies/llm.xml.tftpl`](./infra/modules/environment/policies/llm.xml.tftpl) | API Management v2, the `llm` API with three operations, its policy, the backend, the Application Insights logger and diagnostic | No subscription key; the policy is the only way in (§3.5) |
| [`monitoring.tf`](./infra/modules/environment/monitoring.tf) | Log Analytics workspace (30 days), Application Insights | Both Entra ID only (local authentication off) |
| [`app.tf`](./infra/modules/environment/app.tf) | Container Apps environment (logs through an Azure Monitor diagnostic setting), the app in multiple-revision mode, its Entra ID sign-in (azapi) | The release script owns image, settings and traffic after the first apply (§3.8) |
| [`iam.tf`](./infra/modules/environment/iam.tf) | Every role on the environment's resources (§4) | Only roles in the bootstrap's `grantable_role_ids` |
| [`budget.tf`](./infra/modules/environment/budget.tf) | Monthly budget alert on the group | An alert, not a cap: the caps are the gateway's limits |

### 3.4 The two environments

| Setting | Staging | Production | Why |
|---|---|---|---|
| Gateway tier | Basic v2 | Standard v2 | Both support the LLM policies; Standard v2 has the SLA production needs |
| Search replicas, semantic ranker | 1, free tier | 2, standard | Two replicas give Search's read SLA; staging's semantic queries stay under the free 1,000 a month |
| Container replicas | 0 to 2 | 1 to 5 | Staging scales to zero; production never makes a user wait for a cold start |
| CI token limit | 60,000 / minute, 100 million / month | 40,000 / minute, 10 million / month | Staging carries every pull request's evaluation (about 27 merged pull requests a month at the pipeline's estimate); production only canaries and the daily trace evaluation |
| App token limit | 20,000 / minute, 2 million / month | 60,000 / minute, 30 million / month | Staging's app answers only canaries |
| Traces written | none | 2 % of answers | Traces are personal data; staging serves only the pipeline |
| Budget alert | 300 | 900 | Example values (§6, "Values to replace") |

### 3.5 API Management: the one door to the models

The policy ([`policies/llm.xml.tftpl`](./infra/modules/environment/policies/llm.xml.tftpl)) runs on every request to `/llm/…`:

1. **Who.** `validate-azure-ad-token` accepts only a token from this tenant, for the `https://cognitiveservices.azure.com` audience, obtained by a listed client: the environment's runtime identity, its CI identity, and `extra_gateway_clients`. Anything else gets 401.
2. **How much.** `llm-token-limit`, with one counter per client application. Prompt tokens are estimated *before* the call, so a request over the limit gets 429 with `Retry-After` and never reaches the model. Limits per minute and per month are set per caller class (app, CI, other) in each environment's `main.tf`.
3. **What it cost.** `llm-emit-token-metric` sends prompt, completion and total tokens per caller and per operation to Application Insights. The diagnostic logs no request or response body and no client IP address.
4. **On to Foundry.** Any `api-key` header is removed, and the gateway signs in to Foundry with its own managed identity.

Only three routes exist: chat completions and embeddings on the v1 API (the assistant), and chat completions on the deployment route (the evaluation library's judges). Everything else is 404 at the gateway.

### 3.6 The models and the content filter

Three deployments per environment, each pinned (`NoAutoUpgrade`): `chat` (default `gpt-5-mini` 2025-08-07), `embedding` (`text-embedding-3-small` 1, 1,536 dimensions, which must match the pipeline's `index/config.yaml`; a validation enforces it) and `judge` (`gpt-5.1` 2025-11-13).

The `chat` deployment uses the content filter `assistant`. It is based on `Microsoft.DefaultV2`, but states every filter, so a change to Microsoft's default never changes this assistant silently:

| Filter | Applies to | Setting |
|---|---|---|
| Hate, sexual, violence, self-harm | Prompt and completion | Blocked from **Medium** severity |
| Jailbreak | Prompt | Blocked |
| Indirect attack (instructions hidden in a retrieved document) | Prompt | Blocked |
| Protected material: text, code | Completion | Blocked |

The `judge` keeps Microsoft's default filter. It must read the assistant's answers, attack rows included, and be able to score a bad answer rather than be blocked by it.

### 3.7 Keys

Foundry, Search, Log Analytics and Application Insights all have local authentication (keys) switched off, and the module's tests fail if any is switched back on. The gateway requires no subscription key. The registry has its admin user off. The state account has shared keys and SAS off.

### 3.8 The container app: who owns what

| Part | Owner | Why |
|---|---|---|
| Image, settings (`SEARCH_INDEX` among them), revision name, traffic | The pipeline's release script, after the first apply (`ignore_changes`) | A release is a revision: image, index and settings move, and roll back, together |
| Everything else: identity, registry, ingress, scale limits, probes, sign-in | Terraform | Reviewed like code; never undone by a release |

Container Apps' built-in authentication accepts only tokens for the environment's own API application, from its CI identity plus `extra_api_clients`. Every path except `/healthz` returns 401 without one.

Console logs go through an Azure Monitor diagnostic setting into the resource-specific `ContainerAppConsoleLogs` table, which the trace evaluation reads. The legacy `log-analytics` destination is not used for two reasons, both from Microsoft's migration guide. It writes with the workspace's shared key, which is switched off here. And it uses the HTTP Data Collector API, whose support ended on 14 September 2026.

---

## 4. Security model: identities and access

Each GitHub environment unlocks exactly one identity, because each identity's only federated credential names that environment. No identity trusts a branch or `pull_request` subject.

| GitHub environment | Branches | Reviewers | Identity | Can |
|---|---|---|---|---|
| `infra-plan` | any | — | tf-plan | Reader on all four groups; read the two environment state containers. Plans with `-lock=false` |
| `infra-staging` | `main` | — | tf-apply-staging | Contributor and bounded role admin on `rg-…-staging`; Reader on `shared`; write `tfstate-staging` |
| `infra-production` | `main` | required, not the person who started the run | tf-apply-production | The same, on production |
| `evaluation` | any | — | ci-staging | Build and query staging's indexes; call staging's gateway and the safety evaluators; call staging's API; read the app and the logs |
| `staging` | `main` | — | deploy-staging | Push images; new revisions and traffic on staging's app |
| `evaluation-production` | `main` | — | ci-production | ci-staging's rights, on production |
| `production` | `main` | required, not the person who started the run | deploy-production | New revisions and traffic on production's app |

**Bounded role admin.** Each tf-apply identity must grant roles to the identities it wires up, but must never be able to grant itself Owner. So it holds *Role Based Access Control Administrator* with an ABAC condition: it may create or delete only assignments of the nine roles in `grantable_role_ids`. The bootstrap refuses to list Owner, User Access Administrator, RBAC Administrator or Contributor there, and a test checks it.

**Pull requests.** A pull request can use only `infra-plan` (read-only) and `evaluation` (staging's CI identity). GitHub gives no OIDC token to forks. Within the repository, a branch can run code with ci-staging's rights, which include no write to any app, the registry or production. Production identities accept `main` only.

**Administrators.** Every environment sets `can_admins_bypass = false`, so an administrator cannot skip production's reviewers from the GitHub interface. An administrator can still change the bootstrap; that is the boundary this tier accepts. The bootstrap's own changes are reviewed in a pull request like everything else.

| Runtime identity | Can |
|---|---|
| runtime-<env> (the container app) | Search Index Data Reader on its environment's search service; pull from the registry; call its gateway, which accepts its client ID. **No role on Foundry.** |
| The gateway's own identity | Cognitive Services OpenAI User on its Foundry resource; Monitoring Metrics Publisher on its Application Insights |

---

## 5. Repository contract

| Item | Where it comes from |
|---|---|
| Repository variables `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `AZURE_LOCATION`, `AZURE_NAME`, `AZURE_UNIQUE_SUFFIX`, `TF_STATE_STORAGE`, `API_CLIENT_ID_STAGING`, `API_CLIENT_ID_PRODUCTION` | Written by the bootstrap; read by [`_root.yml`](./.github/workflows/_root.yml) as `ARM_*` and `TF_VAR_*` |
| Repository variables `ACR_LOGIN_SERVER`, `CHAT_DEPLOYMENT`, `EMBEDDING_DEPLOYMENT`, `JUDGE_DEPLOYMENT`, `JUDGE_IS_REASONING_MODEL` | Written by the bootstrap; read by the pipeline |
| `AZURE_CLIENT_ID` in each of the 7 GitHub environments | Written by the bootstrap: the one identity that environment unlocks. Every job reads the same name and gets its environment's identity |
| Environment variables `RESOURCE_GROUP`, `CONTAINER_APP_NAME`, `GATEWAY_URL`, `SEARCH_ENDPOINT`, `AZURE_AI_PROJECT_ENDPOINT`, `API_SCOPE`, `RUNTIME_CLIENT_ID`, `TRACE_SAMPLE_RATE`, `LOG_ANALYTICS_WORKSPACE_NAME` | Written by the bootstrap into `infra-staging`, `evaluation` and `staging` (staging's values) and into `infra-production`, `evaluation-production` and `production` (production's) |
| GitHub environment names | Fixed: they are part of the trusted subjects. Renaming one means changing `github.tf` and re-applying the bootstrap |
| Check names in the ruleset | `required_checks` in the bootstrap: the job names `Lint & tests`, `Index (build and retrieval gate)`, `Evaluation gate` and `terraform-ok`. Rename a job, rename it there |
| Sizes, limits and contacts | Each environment's `main.tf`, reviewed like code; the contacts are example values (§6, "Values to replace") |

None of these is a secret.

---

## 6. One-time setup

### 6.1 The state account (an administrator, once)

Needs **Owner** (or User Access Administrator plus Contributor) on the subscription, an Entra ID role that can register applications (such as **Application Developer**), and admin rights on the GitHub repository.

```bash
az login
az account set --subscription "<subscription id>"
```

```bash
# The one thing Terraform cannot create for itself: where its state lives.
az group create --name rg-assistant-tfstate --location swedencentral
```

```bash
az storage account create --name "<state account>" --resource-group rg-assistant-tfstate \
  --location swedencentral --sku Standard_GZRS --kind StorageV2 \
  --allow-shared-key-access false --allow-blob-public-access false \
  --min-tls-version TLS1_2 --require-infrastructure-encryption true
```

```bash
# Writing the state needs a data role, even for an Owner.
az role assignment create --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --role "Storage Blob Data Contributor" \
  --scope "$(az storage account show -n "<state account>" -g rg-assistant-tfstate --query id -o tsv)"
```

```bash
az storage container create --name tfstate --account-name "<state account>" --auth-mode login
```

### 6.2 The bootstrap

Copy [`infra/bootstrap/terraform.tfvars.example`](./infra/bootstrap/terraform.tfvars.example) to `terraform.tfvars` and fill it in: the subscription, the repository's numeric IDs, the unique suffix, and the production reviewers' numeric GitHub IDs. The GitHub provider uses your own sign-in; no CI job ever holds a token that can change these settings.

```bash
export GITHUB_TOKEN="$(gh auth token)"
```

```bash
terraform -chdir=infra/bootstrap init -backend-config="storage_account_name=<state account>"
```

```bash
terraform -chdir=infra/bootstrap apply
```

Role assignments can take a few minutes to take effect after the apply.

### 6.3 Variables

There is nothing to copy. The bootstrap wrote every repository and environment variable that both workflows read (pipeline README §5 lists them), with values from the naming module. Its outputs show the federated subjects, to compare with a failing run's `sub` claim.

### 6.4 Models and region

Check that the region offers the three models, the safety evaluators, the semantic ranker and API Management v2, and that the subscription has quota:

```bash
az cognitiveservices model list --location swedencentral \
  --query "[?model.name=='gpt-5-mini' || model.name=='gpt-5.1' || model.name=='text-embedding-3-small'].{name:model.name, version:model.version}" -o table
```

Microsoft's retirement dates move; check them before you deploy.

### 6.5 First apply

Merge to `main`, or run the `terraform` workflow by hand. Staging is applied first, then production waits for a reviewer, who reads production's plan in the job summary before approving. The pipeline's first run on `main` then replaces each environment's placeholder revision.

### Values to replace

The apply job refuses to run while a line marked `# EXAMPLE` is left in an environment's `main.tf`:

| File | Values |
|---|---|
| [`infra/environments/staging/main.tf`](./infra/environments/staging/main.tf), [`infra/environments/production/main.tf`](./infra/environments/production/main.tf) | `gateway.publisher_name`, `gateway.publisher_email` (Azure sends gateway notices there), `budget.start_date`, `budget.contact_emails` |

Replace each value with your own and delete its `# EXAMPLE` comment. The sizes in the same files are reasonable starting points, not placeholders; change them in a reviewed pull request.

---

## 7. Operating it

| Situation | What to do |
|---|---|
| Change a model version | Change `models` in the environment's module call, staging first; then the pipeline compares it with main on the same questions (pipeline README §7). For the embedding model, change `index/config.yaml` in the same pull request: every vector changes |
| A caller hits 429 | Read the gateway's token metrics per caller in Application Insights. Raise the limit in that environment's `token_limits` in a pull request, or find the loop |
| Add a client that may call the models | Add its client ID to `extra_gateway_clients`; it shares the `other` limit |
| Add a client that may call the assistant's API | Assign it the `Assistant.Ask` role on that environment's API application, and add its client ID to `extra_api_clients` |
| Change production's reviewers | Change `production_reviewers` in the bootstrap's `terraform.tfvars`, and have an administrator apply the bootstrap |
| A plan shows the container app's image or settings changing | It should not: those are ignored after the first apply. If it does, someone removed an `ignore_changes` entry |
| A federated sign-in fails | Compare the run's `sub` claim with the bootstrap's `federated_subjects` output; the job's `environment:` must be the one its identity trusts |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| One identity per GitHub environment, trusted only from it | Identities trusted from `ref:refs/heads/main` | A `main` trust lets any job on `main` become that identity; an environment trust adds the environment's own rules (branches, reviewers), so the gate and the identity cannot drift apart |
| GitHub environments, reviewers and variables in the bootstrap, applied by an administrator | A separate `global` root applied by CI with a GitHub App key | Those settings *are* the access control: an identity that could apply them could loosen its own gate. This also removes a stored App key |
| One module, two roots | Two copies, or workspaces | The same code by construction; each root has its own state container and its own apply identity |
| Keyless gateway: Entra ID tokens only | API Management subscription keys, with OAuth on top | Microsoft presents token validation at the gateway as defence in depth, not a replacement for keys. Here every caller is an Azure workload with a managed identity, and a key would be the only secret in the system. The trade-off: callers are told apart by client application, so there is no per-team key to hand out (§9) |
| The app has no Foundry role | The app calls Foundry directly, and the gateway is optional | If the app could reach Foundry directly, limits and metrics could be bypassed by a code change |
| The CI identity keeps Foundry User on the project | Route the safety evaluators through the gateway | The evaluators are a Foundry project service, not an OpenAI-shaped API the gateway's policies understand. The role carries data actions on Foundry, so the CI identity could call deployments directly; the pipeline's ceilings bound it, and only evaluation environments can use it |
| The content filter states every filter | Use `Microsoft.DefaultV2` as is | A default can change; the assistant's filter changes only in a pull request |
| Logs through an Azure Monitor diagnostic setting | The `log-analytics` destination | §3.8 |
| Saved plan applied after the reviewer reads it | Plan and apply in one job | In production, the reviewer approves the exact change, and Terraform refuses it if the state moved in between |
| One registry, built in staging | One registry per environment | Production deploys the digest staging tested; there is nothing to copy |
| azapi for the app's authentication settings | Wait for azurerm | azurerm 5.16 has no resource for Container Apps authentication; the API version used is generally available (GA), not a preview |

---

## 9. When to move to the next tier

- Private networking is required → private endpoints for Foundry, Search, the gateway and the app, and self-hosted runners.
- A subscription per environment, or several teams sharing the platform → management groups, Azure Policy, and a platform repository.
- Per-team or per-user limits and chargeback → gateway products and subscriptions per team, or a user identifier the gateway can trust.
- Customer-managed keys for the state, Search and Foundry; diagnostic logs of every state read.

---

## 10. Validation and known limitations

**Validated:**
- `terraform fmt`, `terraform validate` (every root and module, against the locked providers) and `terraform test` pass:
  - bootstrap 12/12;
  - environment module 12/12;
  - staging 2/2 and production 2/2.

  The tests run against mock providers, with no Azure, Entra ID or GitHub account.
- TFLint (azurerm ruleset) and Trivy report no findings.
- The rendered gateway policy is well-formed XML; the tests check its client list, its three token limits and its sign-in to Foundry.
- Every resource attribute was checked against the provider schemas of azurerm 5.16, azuread 3.10, azapi 2.14 and github 6.13. The policy elements were checked against Microsoft's API Management policy reference; the content-filter names against the examples of Azure's REST (representational state transfer) API.
- Lock files cover Linux, macOS and Windows on amd64, and Linux and macOS on arm64.

**Not executed:** any apply. The Azure-side checks only happen there: quota, region support for the three models, the evaluators, the semantic ranker and API Management v2, the gateway policy accepted by API Management, and the authentication settings accepted by Container Apps.

**Accepted findings and limitations:**
- Public network access on Foundry, Search, the gateway, the app and the state account, each protected by Entra ID. GitHub-hosted runners have no fixed addresses; private networking is the Enterprise tier.
- Trivy's storage logging finding (`AZU-0057`) is accepted inline: it only recognises the classic Storage Analytics settings, while the state's reads, writes and deletes are logged through Azure Monitor (`audit.tf`).
- The CI identity can call the model deployments directly (§8).
- An administrator of the repository and the subscription can change the bootstrap. This tier makes the change visible and reviewable; it does not make it impossible.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Checks; plans of both roots on pull requests; staging then production on `main`; `terraform-ok` |
| [`.github/workflows/_root.yml`](./.github/workflows/_root.yml) | Plan one root in `infra-plan`; apply that saved plan in `infra-<env>` |
| [`infra/bootstrap/`](./infra/bootstrap/main.tf) | State, groups, identities, registry, API applications, GitHub settings; tests |
| [`infra/modules/naming/`](./infra/modules/naming/main.tf) | Every name and address |
| [`infra/modules/environment/`](./infra/modules/environment/main.tf) | One environment; tests |
| [`infra/environments/staging/`](./infra/environments/staging/main.tf), [`infra/environments/production/`](./infra/environments/production/main.tf) | The two roots, their sizes, lock files and tests |
| [`infra/.tflint.hcl`](./infra/.tflint.hcl) | TFLint configuration |
