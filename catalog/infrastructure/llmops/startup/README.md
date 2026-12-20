# LLMOps · Startup: an LLM assistant's Azure infrastructure, keyless, as code

**What this is.** The Terraform code that creates everything the [LLMOps · Startup pipeline](../../../pipelines/llmops/startup/README.md) needs on Azure:
- a Microsoft Foundry resource with two pinned model deployments: the assistant's, and a separate judge that scores it;
- the container service that answers users, protected by Entra ID sign-in;
- the image registry, the logs and a budget alert;
- the identities the pipeline uses, trusted from GitHub without any stored key.

**The problem it solves.** An LLM feature sits on settings that are easy to get wrong by hand and hard to notice afterwards:
- A model deployment left on automatic upgrades changes the product with no pull request.
- An API key copied into a pipeline secret works until it leaks.
- An endpoint published without sign-in is an open, metered model anyone can call on your bill.
- The judge that scores the assistant ends up as the same deployment as the assistant, so changing the model moves the grading with it.

Written as code, every one of these settings is reviewed, tested and recreated identically.

**How it works**, in three steps:

1. **Bootstrap, once, by an administrator** ([`infra/bootstrap`](./infra/bootstrap/main.tf)):
   - the Terraform state, readable only with Entra ID;
   - two resource groups;
   - four identities for GitHub Actions, each trusted only from the exact repository, branch or environment that needs it;
   - the assistant's API registered in Entra ID.
2. **The application stack, from `main`** ([`infra`](./infra/main.tf)):
   - the Foundry resource and project, with API keys switched off;
   - the two model deployments, never upgraded automatically;
   - the registry and the Container Apps environment and app, with Entra ID authentication on every path but the health check;
   - the roles, the logs and the budget.

   A pull request shows the plan; merging applies it.
3. **Hand over to the pipeline.** Both roots print `github_variables`: the repository variables the pipeline reads, under their exact names.

**What you need:** an Azure subscription with quota for the two models in one region, and an administrator who can grant roles and register an application in Entra ID, once (§6). **What you get:**
- No key, password or client secret anywhere: not in GitHub, not in the app, not in Terraform.
- Model versions that change only through a pull request.
- An endpoint that refuses any caller without a token for it.
- A CI identity that cannot grant itself more rights.

> **Size:** 1–15 engineers, one subscription, one region, one LLM feature.
> **Goal:** the infrastructure of an LLM feature, reviewed and reproducible, with **no stored credential** and **no silent model change**.
> **Platform:** Terraform 1.17 · azurerm 5.16 · azuread 3.10 · azapi 2.14 (one resource) · Azure, with state in Azure Storage.

### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your team | §1, then §9 |
| See what is created, and where | §2 |
| Understand each resource and its settings | §3 |
| Know what protects it, and what is accepted | §4 |
| Set it up | §5, then §6 |
| Set it up in your accounts, in order, with every value and the command that gives it | [The tutorial](./TUTORIAL.md) |
| Change a model, add a client, roll back | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| IaC (infrastructure as code), Terraform | Describing cloud resources in files that are reviewed, versioned and applied by a tool. Terraform is that tool: it compares the files with what exists and makes the difference. |
| State, backend | Terraform's record of what it manages, kept here in an Azure Storage container and locked during a change. |
| Root, bootstrap | A root is a folder Terraform applies on its own. The bootstrap root creates what the other one needs before it can run, and is applied by an administrator. |
| Provider: azurerm, azuread, azapi | The plugins Terraform uses to talk to Azure (azurerm), to Entra ID (azuread), and to any Azure API that azurerm does not cover yet (azapi). |
| LLM (large language model), LLMOps (LLM operations) | LLM: a model that generates text from instructions, such as OpenAI's GPT (generative pre-trained transformer) models. LLMOps: the practices that version, evaluate, ship and watch LLM features as reliably as ordinary code. |
| CI (continuous integration), CLI (command-line interface), SDK (software development kit) | CI: checking and shipping every change automatically. CLI: here the Azure CLI, `az`. SDK: a library for calling a service, here Azure's for Python. |
| Microsoft Foundry, project, deployment | Azure's service for hosting models (resource kind `AIServices`). A project groups evaluations; the safety evaluators run in it. A deployment is one model at one fixed version, under a name the code uses. |
| Judge | The second model deployment, which scores the assistant's answers in the pipeline. |
| Azure Container Apps, revision | A service that runs containers without managing servers. Each release is a new revision; several can run at once, with traffic split between them. |
| ACR (Azure Container Registry) | Azure's registry for container images. |
| Entra ID, app registration, app role | Microsoft's identity service. An app registration represents the assistant's API; an app role (`Assistant.Ask`) is the permission a client must be assigned to get a token for it. |
| Managed identity, federated credential | An identity with no password. A federated credential lets a managed identity accept GitHub's sign-in for one exact subject. |
| OIDC (OpenID Connect), subject | GitHub proves which repository, branch or environment a run comes from with a short-lived OIDC token; its subject (`sub`) names them. Entra ID exchanges a token with an expected subject for an Azure token. |
| RBAC (role-based access control), ABAC (attribute-based access control) condition | RBAC: a role granted to an identity on one scope. An ABAC condition narrows a role further, here to "only these roles may be assigned". |
| GUID (globally unique identifier), URI (uniform resource identifier) | A GUID is the fixed ID of a built-in role, a tenant or a client application. The API's URI, `api://<client ID>`, names it in token requests. |
| SAS (shared access signature) | A signed storage URL that grants access without Entra ID; switched off here. |
| SKU (stock keeping unit) | Azure's name for a service's tier or deployment type, such as `GlobalStandard`. |
| HCL (HashiCorp configuration language) | Terraform's language; one repository variable holds an object written in it. |
| TFLint, Trivy | A Terraform linter (with Azure rules) and a misconfiguration scanner. Accepted Trivy findings are inline comments with their reason. |
| GZRS (geo-zone-redundant storage) | Storage copied across three zones in the region and to a second region. |

---

## 1. Who this is for

| You are… | This tier fits when… | Move up when… |
|---|---|---|
| A small team shipping its first LLM feature on Azure | One region, one environment, public endpoints protected by Entra ID are acceptable | You need staging and production, a gateway with per-client token limits, or retrieval with a search index (→ Scale-up) |
| A team that set up its Azure OpenAI resource by hand | You want the deployments, the keys-off setting and the endpoint's sign-in to be reviewed and testable | Your security policy requires private networking (→ Enterprise) |

---

## 2. Infrastructure at a glance

```mermaid
flowchart TB
  subgraph GH[GitHub Actions]
    P[tf-plan<br/>pull requests]
    A[tf-apply<br/>environment infrastructure]
    E[eval<br/>pull requests · main]
    D[deploy<br/>main · environment production]
  end
  subgraph S[rg-assistant-tfstate · administrators only]
    ST[(state<br/>Entra ID only)]
    ID[the four identities]
  end
  subgraph R[rg-assistant · tf-apply]
    F[Foundry resource · keys off]
    PJ[project<br/>safety evaluators]
    C[deployment chat<br/>pinned]
    J[deployment judge<br/>pinned]
    CR[(registry)]
    APP[container app<br/>Entra ID authentication]
    L[(Log Analytics)]
  end
  E -->|OpenAI User| C & J
  E -->|Foundry User| PJ
  E -->|token for the API| APP
  D -->|AcrPush| CR
  D -->|Container Apps Contributor| APP
  APP -->|runtime identity · OpenAI User| C
  APP -->|AcrPull| CR
  APP --> L
  A -->|Contributor + bounded role admin| R
  P -->|Reader| R
```

| Root | Applied by | Contains |
|---|---|---|
| `infra/bootstrap` | An administrator, by hand (§6.1) | State storage (imported), both resource groups, resource provider registrations, four CI identities and their federated credentials, their roles, the API's Entra ID application |
| `infra` | `tf-apply`, from `main` | Foundry resource and project, deployments `chat` and `judge`, registry, Log Analytics, Container Apps environment and app, runtime identity, authentication settings, every application role assignment, budget |

---

## 3. Resource walkthrough

### 3.1 `infra/bootstrap`: what Terraform needs before it can run

**State** ([`state.tf`](./infra/bootstrap/state.tf)). The resource group `rg-<name>-tfstate`, the storage account and its `tfstate` container are created by hand once (§6.1) and adopted by import blocks. The account's settings:
- **Entra ID only.** Shared keys, SAS tokens, local users and public blobs are off, and OAuth is the default in the portal. Both roots' backends use `use_azuread_auth`.
- **Durability.** Versioning keeps every previous state; deleted blobs and containers can be recovered for 30 days.
- **Redundancy and encryption.** GZRS replication and infrastructure (double) encryption.
- **Protection from deletion.** A `CanNotDelete` lock, plus `prevent_destroy` on the account and the container.
- **Access logs** ([`audit.tf`](./infra/bootstrap/audit.tf)). Every read, write and delete on the state's blobs is logged: who, which operation, which blob, when, with what result. The logs go through an Azure Monitor diagnostic setting into the `StorageBlobLogs` table of a workspace of their own, `log-<name>-tfstate`, in the state group, kept 90 days by default (`state_log_retention_days`). The workspace accepts Entra ID only and has its own `CanNotDelete` lock. `tf-apply` can read these logs (it has Reader on the state group) but can neither change the setting nor delete them.

**Two resource groups.** `rg-<name>-tfstate` holds the state and the CI identities; only administrators change it. `rg-<name>` holds the application, and is all that `tf-apply` can write to. So the identity that applies changes can neither delete its own state nor edit its own trust.

**Resource providers** ([`services.tf`](./infra/bootstrap/services.tf)). Registered explicitly, because registration is subscription-wide and the application identity has no subscription rights. Both providers set `resource_provider_registrations = "none"`, so Terraform never registers anything on its own.

**Four identities** ([`main.tf`](./infra/bootstrap/main.tf)). One user-assigned managed identity per role. Each trusts only the GitHub subjects it needs, compared **exactly** by Entra ID:

| Identity | Trusted subjects (context part) | Why |
|---|---|---|
| `tf-plan` | `pull_request` | Plans on pull requests; read-only |
| `tf-apply` | `environment:infrastructure` | The apply job runs in that environment: required reviewers there gate every apply |
| `eval` | `pull_request`, `ref:refs/heads/main` | Evaluates every pull request, and the release on `main` |
| `deploy` | `ref:refs/heads/main`, `environment:production` | Builds the release on `main`; promotes it in the `production` environment |

A job that declares an environment gets an `environment:` subject instead of a `ref:` one, which is why the two kinds are mixed. The subject prefix is built from names **and** numeric IDs (`repo:OWNER@OWNER_ID/REPO@REPO_ID`), the immutable format, which a renamed or re-registered repository cannot match. Set `oidc_subject_format = "legacy"` if your repository's tokens still carry `repo:OWNER/REPO`.

**Roles** ([`iam.tf`](./infra/bootstrap/iam.tf)):

| Identity | Role | Scope |
|---|---|---|
| `tf-plan` | Reader | Both groups (a plan reads the identities by name) |
| `tf-plan` | Storage Blob Data Reader | State container (plans run with `-lock=false`) |
| `tf-apply` | Contributor | Application group |
| `tf-apply` | Role Based Access Control Administrator, **with a condition** | Application group |
| `tf-apply` | Reader | State group |
| `tf-apply` | Storage Blob Data Contributor | State container |

Contributor cannot grant roles, and the application stack must grant seven. Role Based Access Control Administrator can, but on its own it could also grant Owner to anyone, itself included. The ABAC condition, in Microsoft's documented format, lets it create or delete a role assignment **only** if the role is one of the role IDs in `grantable_role_ids`:
- Cognitive Services OpenAI User;
- Foundry User;
- AcrPull and AcrPush;
- Container Apps Contributor;
- Reader.

A validation refuses Owner, User Access Administrator, RBAC Administrator and Contributor in that list.

**The API's Entra ID application** ([`api.tf`](./infra/bootstrap/api.tf)). An app registration `<name> API` set up as follows:
- identifier URI `api://<client ID>`, and v2 access tokens;
- one app role, `Assistant.Ask`, for applications;
- its service principal requires an assigned role (`app_role_assignment_required`), so Entra ID refuses a token to any client that was not given the role;
- the role is assigned to the `eval` identity.

Creating applications needs Entra ID rights that `tf-apply` does not have, which is why this lives here.

### 3.2 `infra`: what the pipeline runs on

**Foundry resource and project** ([`foundry.tf`](./infra/foundry.tf)):
- `azurerm_cognitive_account` with `kind = "AIServices"`, `project_management_enabled = true` and a custom subdomain;
- `local_auth_enabled = false`: there are no API keys, so every call carries an Entra ID token;
- the project `assistant`, where the pipeline's safety evaluators run.

**Two deployments, pinned.**
- `chat` (default `gpt-5-mini` `2025-08-07`) and `judge` (default `gpt-5.1` `2025-11-13`), both `GlobalStandard`.
- `version_upgrade_option = "NoAutoUpgrade"`. The provider's default, `OnceNewDefaultVersionAvailable`, would change the assistant, or worse the judge, whenever Microsoft moved the default version, with no pull request and no evaluation.
- Names, versions, SKU and capacity are variables. Capacity is in thousands of tokens per minute: a hard ceiling on throughput, and so on spend per minute.

**Registry** ([`registry.tf`](./infra/registry.tf)). ACR Basic, with the admin user and anonymous pull off. The runtime identity pulls with AcrPull, and the deploy identity pushes with AcrPush.

**Logs** ([`logs.tf`](./infra/logs.tf)). A Log Analytics workspace with shared-key access off and 30-day retention by default. The Container Apps environment sends its logs there through an Azure Monitor diagnostic setting, into the `ContainerAppConsoleLogs` and `ContainerAppSystemLogs` tables. The older `log-analytics` destination is not used: it writes with the workspace's shared key, through an API whose support ended on 14 September 2026. The service logs one JSON line per answer (prompt id, version and hash, model, tokens, latency) and never the question or the answer.

**Container Apps** ([`app.tf`](./infra/app.tf)):

| Setting | Value | Why |
|---|---|---|
| Revision mode | `Multiple` | A release starts with no traffic, is evaluated on its `candidate` label address, then promoted; the previous revision stays ready for a rollback |
| Replicas | 0 to `max_replicas` (3) | No traffic, no cost; and a ceiling |
| Identity | User-assigned `id-<name>-runtime` | Calls the `chat` deployment (OpenAI User) and pulls images (AcrPull); nothing else |
| Environment variables | `AZURE_CLIENT_ID`, `AZURE_TOKEN_CREDENTIALS=ManagedIdentityCredential`, `AZURE_OPENAI_ENDPOINT`, `CHAT_DEPLOYMENT` | The Azure SDK signs in with the managed identity and nothing else |
| Probes | Readiness and liveness on `/healthz` | A revision that does not start never receives traffic |
| Ignored changes | The image, the revision suffix, the traffic weights | The pipeline owns releases and traffic; an apply must not undo a release |

The first revision runs `placeholder_image`. It is replaced by the pipeline's first release on `main`, and is the only revision that never went through the evaluation gate.

**Authentication** ([`auth.tf`](./infra/auth.tf)). Container Apps' built-in authentication, with Entra ID:
- every path except `/healthz` returns **401** without a valid token;
- a valid token is issued by this tenant (v2 issuer), for the API's client ID or `api://<client ID>`, to an allowed client application;
- the allowed clients are the `eval` identity plus `extra_allowed_clients`;
- no client secret: the platform only validates tokens.

This one resource uses azapi, because azurerm 5.16 has no resource for `authConfigs`. The API version is GA (`2026-07-01`), and `terraform validate` checks the body against the provider's embedded Azure schema, so a misspelled property fails in CI.

**Roles** ([`iam.tf`](./infra/iam.tf)):

| Identity | Role | Scope |
|---|---|---|
| runtime | Cognitive Services OpenAI User | Foundry resource |
| runtime | AcrPull | Registry |
| eval | Cognitive Services OpenAI User | Foundry resource (both deployments) |
| eval | Foundry User | Project (safety evaluators) |
| deploy | AcrPush | Registry |
| deploy | Container Apps Contributor | The container app |
| deploy | Reader | Application group (the Azure CLI reads the registry and the environment) |

**Budget** ([`budget.tf`](./infra/budget.tf)). A monthly alert on the resource group at 80 % of actual and 100 % of forecast spend. Azure budgets notify; they do not stop anything. The hard limits are the deployments' capacity, `max_replicas`, and the pipeline's token ceiling per evaluation.

---

## 4. Security model

| Threat | Control |
|---|---|
| A stored credential leaks | None exists: OIDC to managed identities for CI; a managed identity for the app; keys off on Foundry, storage and Log Analytics; no registry admin user; no client secret on the API |
| A fork, branch or other repository signs in | Exact subjects per identity, from names and numeric IDs; nothing that changes Azure trusts `pull_request` (tested) |
| The CI identity escalates | `tf-apply` writes only the application group; it can grant only six listed roles (ABAC condition, tested); its own identity and state are in a group it cannot change |
| Anyone calls the model on your bill | No keys; the endpoint requires an Entra ID token for the API, from an allowed client that holds the app role, checked by Entra ID and by Container Apps (tested) |
| The model changes silently | `NoAutoUpgrade` on both deployments (tested); versions are variables reviewed in pull requests |
| The state is lost or edited | Entra ID only, versioning, soft delete, GZRS, delete lock, `prevent_destroy` |
| Runaway cost | Deployment capacity, replica ceiling, budget alert, and the pipeline's token ceiling |

**Residual risks, stated:**
- **Foundry User includes `listKeys`.** The evaluation identity needs this role for the safety evaluators, and the role includes permission to list the resource's keys. Keys are off, so they open nothing. A test fails if `local_auth_enabled` is ever set back to true.
- **Public network endpoints.** The Foundry resource, the registry, the state account and the app are reachable from the internet. Every one of them requires an Entra ID token. GitHub-hosted runners have no fixed addresses, so firewall rules would not help at this tier. Private endpoints and private runners are the Enterprise tier.
- **The first revision is the placeholder image** until the pipeline's first release (§3.2).

Accepted Trivy findings are inline next to the resource, with these reasons: `AZU-0012` (network rules), `AZU-0057` (classic logging: the state's access is logged through Azure Monitor instead, §3.1) and `AZU-0060` (customer-managed keys).

---

## 5. Repository contract

| Item | Where it comes from |
|---|---|
| `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `AZURE_TF_PLAN_CLIENT_ID`, `AZURE_TF_APPLY_CLIENT_ID`, `AZURE_EVAL_CLIENT_ID`, `AZURE_DEPLOY_CLIENT_ID`, `AZURE_LOCATION`, `AZURE_RESOURCE_GROUP`, `AZURE_NAME`, `API_CLIENT_ID`, `API_SCOPE`, `TF_STATE_STORAGE` | Bootstrap output `github_variables` |
| `AZURE_UNIQUE_SUFFIX` | You choose: 4–8 lowercase letters and digits, making the Foundry subdomain and registry name globally unique |
| `TF_BUDGET` | You choose, as an HCL object: `{amount=150,start_date="2027-01-01T00:00:00Z",contact_emails=["ops@example.com"]}`. Repository variables are visible to everyone who can read the repository, so use a team address |
| `AZURE_OPENAI_ENDPOINT`, `AZURE_AI_PROJECT_ENDPOINT`, `CHAT_DEPLOYMENT`, `JUDGE_DEPLOYMENT`, `JUDGE_IS_REASONING_MODEL`, `CONTAINER_APP_NAME`, `CONTAINER_APP_DEFAULT_DOMAIN`, `ACR_LOGIN_SERVER` | Application output `github_variables`, for the pipeline |
| GitHub environments | `infrastructure` (apply) and `production` (promote): their names are part of the trusted subjects |

None of these is a secret.

---

## 6. One-time setup

### 6.1 Bootstrap (an administrator, once)

Needs **Owner** (or User Access Administrator plus Contributor) on the subscription, and an Entra ID role that can register applications, such as **Application Developer**.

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

Then copy [`infra/bootstrap/terraform.tfvars.example`](./infra/bootstrap/terraform.tfvars.example) to `terraform.tfvars`, fill it in, and apply:

```bash
terraform -chdir=infra/bootstrap init -backend-config="storage_account_name=<state account>"
```

```bash
terraform -chdir=infra/bootstrap apply
```

Role assignments can take a few minutes to take effect after the apply.

### 6.2 Models and region

Check that the region offers both models and the safety evaluators, and that the subscription has quota:

```bash
az cognitiveservices model list --location swedencentral \
  --query "[?model.name=='gpt-5-mini' || model.name=='gpt-5.1'].{name:model.name, version:model.version, skus:model.skus[].name}" -o table
```

Microsoft's model retirement schedule listed `gpt-5-mini` `2025-08-07` as GA, retiring 2027-07-13, when this was written. `gpt-4.1` was already deprecated, which is why it is not the default. Check the schedule again before you deploy.

### 6.3 GitHub environments and variables

1. Create the environments `infrastructure` and `production`; add required reviewers if a person must approve each apply or each release.
2. Set the bootstrap's `github_variables` as repository variables, and add `AZURE_UNIQUE_SUFFIX` and `TF_BUDGET` (§5).

### 6.4 First apply, then the pipeline's variables

Merge to `main`: the `Apply` job creates the application stack and prints its `github_variables` in the job summary. Set them as repository variables too. The pipeline's first run on `main` then replaces the placeholder revision.

### 6.5 Ruleset on `main`

Require review and the `Format, validate, test, lint, scan` and `Plan` checks.

---

## 7. Operating it

| Situation | What to do |
|---|---|
| Change the assistant's model | Change `models.chat` in a pull request. The plan shows the deployment's new model; once applied, the pipeline's next evaluation scores it with the unchanged judge |
| Change the judge | A separate, deliberate pull request. Re-baseline the pipeline's thresholds on the new judge, because scores from two judges are not comparable |
| A model version is being retired | Microsoft announces dates in advance. Move to the replacement in a pull request, before the date; with `NoAutoUpgrade`, Azure will not do it for you until retirement |
| Allow another application to call the API | Assign it the `Assistant.Ask` app role in Entra ID, and add its client ID to `extra_allowed_clients` |
| Roll back a release | The pipeline's job summary prints the command; Terraform ignores traffic weights, so an apply does not interfere |
| A sign-in fails with `AADSTS700213` (no matching federated identity record) | The subject GitHub sent does not match. Compare the bootstrap output `federated_subjects` with the `sub` claim, then check `oidc_subject_format` and the environment names |
| The budget alert fires | Check token use in the pipeline reports and the deployments' metrics; lower capacity or `max_replicas` |

---

## 8. Design decisions and trade-offs

| Decision | Alternative | Why this one |
|---|---|---|
| State and CI identities in their own group, applied by an administrator | One group for everything | `tf-apply` cannot delete its state or edit its own trust |
| Role Based Access Control Administrator with an ABAC condition | User Access Administrator, or assigning roles by hand | The application's roles stay in code without giving `tf-apply` the power to grant Owner |
| Container Apps' built-in Entra ID authentication | API keys in a header; API Management in front | No secret to rotate, callers are listed identities; API Management (token limits per client) is the Scale-up tier |
| azapi for `authConfigs` only | azapi everywhere; a script | azurerm covers everything else with typed resources and plan-time checks; azapi's schema validation covers the one gap |
| `NoAutoUpgrade` on both deployments | The default automatic upgrade | A model change must be a reviewed, evaluated change |
| Separate judge deployment | One deployment for answers and judging | Changing the assistant's model must not change how it is scored |
| Placeholder first revision | Build an image before Terraform | Terraform stays independent of the application's build; the pipeline's first release replaces it |
| `GlobalStandard` deployments | `DataZoneStandard` or regional `Standard` | Highest default quota and availability; choose a data-zone or regional type if data must stay in a geography (a variable) |

---

## 9. When to move to the next tier

- Staging and production, each evaluated → one root per environment.
- Several clients or teams call the model → **API Management** as a model gateway, with token limits and token metrics per client.
- The documents outgrow the prompt → a **search index** for retrieval (Azure's search service), keyless.
- Content filters tuned per deployment → `azurerm_cognitive_account_rai_policy`.
- Policy requires private networking → private endpoints and GitHub-hosted runners in your virtual network (Enterprise).

---

## 10. Validation and known limitations

**Validated:**
- `terraform fmt` and `terraform validate` pass on both roots against azurerm 5.16.0, azuread 3.10.0 and azapi 2.14.0, including the azapi body against its embedded schema. A misspelled property was tried and rejected.
- `terraform test` with mock providers: **11 bootstrap tests** and **8 application tests**. They cover:
  - exact subjects in both formats, no wildcard, and no write identity usable from a pull request;
  - every role GUID in both clauses of the condition, and that Owner cannot be made grantable;
  - the state account's settings, and that its reads, writes and deletes are logged to a locked workspace in the state group;
  - the API's app role requirement and token version;
  - keys off, `NoAutoUpgrade`, the separate judge, and the authentication settings;
  - that the roles are exactly the grantable ones;
  - both outputs' variable names.
- TFLint with the `terraform` (all rules) and `azurerm` 0.33.0 rulesets, and Trivy, with the accepted findings in §4.
- The lock files hold hashes for five platforms.

**Not validated, and what to watch for on a first apply:**
- No plan or apply against a real subscription was run.
- Model and safety-evaluator availability and quota are per region and change over time (§6.2).
- Whether the evaluation identity's Foundry User role on the project is enough for the safety evaluators, or must also be granted on the Foundry resource, should be checked on the first pipeline run. The error names the missing permission.
- The import IDs of the state group, account and container follow the provider's documented formats.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check, plan on pull requests, apply from `main` |
| [`infra/bootstrap/state.tf`](./infra/bootstrap/state.tf) | State group, account and container (imported), application group, delete lock |
| [`infra/bootstrap/audit.tf`](./infra/bootstrap/audit.tf) | The state's access logs: workspace, diagnostic setting, delete lock |
| [`infra/bootstrap/main.tf`](./infra/bootstrap/main.tf) | The four CI identities and their federated credentials |
| [`infra/bootstrap/iam.tf`](./infra/bootstrap/iam.tf) | CI roles, with the role-assignment condition |
| [`infra/bootstrap/api.tf`](./infra/bootstrap/api.tf) | The API's Entra ID application, app role and assignment |
| [`infra/bootstrap/services.tf`](./infra/bootstrap/services.tf) | Resource provider registrations |
| [`infra/foundry.tf`](./infra/foundry.tf) | Foundry resource, project, `chat` and `judge` deployments |
| [`infra/app.tf`](./infra/app.tf), [`infra/auth.tf`](./infra/auth.tf) | Runtime identity, Container Apps environment and app, Entra ID authentication |
| [`infra/registry.tf`](./infra/registry.tf), [`infra/logs.tf`](./infra/logs.tf), [`infra/budget.tf`](./infra/budget.tf) | Registry, Log Analytics, budget alert |
| [`infra/iam.tf`](./infra/iam.tf) | Every application role assignment |
| [`infra/tests/`](./infra/tests/app.tftest.hcl), [`infra/bootstrap/tests/`](./infra/bootstrap/tests/bootstrap.tftest.hcl) | Unit tests with mock providers |
| [`infra/.tflint.hcl`](./infra/.tflint.hcl) | TFLint rulesets |
| `terraform.tfvars.example` (both roots) | Example inputs |
