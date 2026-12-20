# LLMOps · Enterprise: a private RAG assistant on Azure, one subscription per environment, as code

**What this is.** The Terraform code that creates everything the [LLMOps · Enterprise pipeline](../../../pipelines/llmops/enterprise/README.md) needs on Azure, across three subscriptions:
- **shared:** the Terraform state, every identity, and one private container registry;
- **staging** and **production:** each with its own landing zone and the same environment:
  - a private network, private DNS (domain name system) zones, a NAT (network address translation) gateway for the CI runners, GitHub's network settings, and Azure Policy guardrails with the Deny effect;
  - Azure AI Search, a Microsoft Foundry resource with pinned model deployments and an explicit content filter, and Azure AI Content Safety;
  - Azure API Management as the only route to the models: it checks the caller, screens the message with Content Safety, then meters tokens;
  - the container service that answers users, on an internal environment with no public address;
  - logs, token metrics and a budget alert.

Nothing in staging or production answers on the internet. A bootstrap, applied by an administrator, creates the shared resources, both landing zones and the repository's GitHub settings, which are the access control itself. A Conftest policy reads every plan before anyone can approve it.

**The problem it solves.** At this size, "protected by Entra ID" is not enough on its own:
- A security policy that requires private networking rules out every public endpoint, including the AI gateway's and the CI runners' way in.
- Staging and production in one subscription share quotas, policies and administrators: a mistake in one reaches the other.
- A team that owns the environment's Terraform could also change its network, and so open it.
- A model's content filter sees the retrieved documents only as part of the prompt; an instruction planted in a document needs a check that reads it as a document.
- A rule that lives only in a review checklist ("no public endpoint", "no key") is forgotten the day nobody reads that line of the plan.

Here the network is applied by an administrator and the environments can only attach to it. Azure Policy refuses public services in each environment's subscription, and the gateway screens every message before any model reads it.

**How it works**, in five steps:

1. **Bootstrap, once, by an administrator** ([`infra/bootstrap`](./infra/bootstrap/main.tf)), in the shared subscription:
   - the state: one container per root;
   - seven pipeline identities, each trusted from **one** GitHub environment, and two runtime identities;
   - the registry, Premium, with public access disabled;
   - one Entra ID application per environment for the assistant's API;
   - the eight GitHub environments with their branch rules and reviewers (`model-risk` among them), every variable both workflows read, and the ruleset on `main`.
2. **Landing zones, from the same bootstrap** ([`infra/modules/landing-zone`](./infra/modules/landing-zone/main.tf)), in each environment's subscription:
   - two resource groups: the environment's, and its network's;
   - the network, its four subnets, their security groups, the private DNS zones and the registry's private endpoint;
   - the runners' NAT gateway and GitHub's network settings;
   - three Deny policies and the Terraform identities' roles.
3. **GitHub's side of the runners, by an organisation owner** (§6.3): a network configuration that uses the runner subnet, and one runner group per environment.
4. **Staging, then production, from `main`** ([`infra/environments/*`](./infra/environments/staging/main.tf), calling [`infra/modules/environment`](./infra/modules/environment/main.tf)):
   - a pull request plans both, and Conftest checks each plan;
   - a merge applies staging, then production after a reviewer has read production's plan.

   What is applied is the saved plan file that was reviewed.
5. **Nothing to copy by hand, except two IDs** (§6.3). Every name and address comes from one naming module, so the bootstrap writes each GitHub variable with the same value the environment will create, before it exists.

**What you need:**
- three Azure subscriptions in one tenant, in a region with quota for three models, Azure AI Search with the semantic ranker, Content Safety and API Management Standard v2;
- an administrator who can grant roles in all three, register applications in Entra ID, and administer the GitHub repository;
- a GitHub organisation on a plan that offers Azure private networking for GitHub-hosted runners, and an owner of that organisation, once (§6).

**What you get:**
- No public data plane in staging or production, and Azure itself refuses one.
- No key, password, client secret or GitHub App key anywhere.
- Staging and production in separate subscriptions, with separate networks, state containers, identities and API applications.
- Every model call checked, screened and metered at one gateway.
- Production changes that wait for a reviewer who did not start the run, and cannot be pushed through by an administrator either.

> **Size:** 100+ engineers, several teams changing the assistant, a model-risk or compliance function, regulated customer data.
> **Goal:** the Scale-up tier's guarantees, plus **nothing reachable from the internet**, **a subscription per environment**, and **organisation rules checked on every plan**.
> **Platform:** Terraform 1.17 · azurerm 5.16 · azuread 3.10 · azapi 2.14 · GitHub provider 6.13 · Conftest 0.71 · Azure, with state in Azure Storage.

### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your team | §1, then §9 |
| See what is created, and where | §2, §3.1–3.2, §3.5–3.6 |
| Understand the gateway's content check | §3.3 |
| Know why Terraform runs on standard runners | §3.4 |
| Understand the gateway, the models and the app | §3.7–3.8 |
| Know which identity can do what, and what Azure refuses | §4 |
| Set it up | §5, then §6 |
| Set it up in your accounts, in order, with every value and the command that gives it | [The tutorial](./TUTORIAL.md) |
| Change a model, a limit, a reviewer; add a client | §7 |
| Know why it is built this way, and where it departs from the design | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| IaC (infrastructure as code), Terraform | Describing cloud resources in files that are reviewed, versioned and applied by a tool. Terraform is that tool: it compares the files with what exists and makes the difference. |
| State, backend, saved plan | Terraform's record of what it manages, kept here in Azure Storage and locked during a change. A saved plan is the exact set of changes Terraform printed; applying it changes nothing else, and Terraform refuses it if the state moved since. |
| Root, module, bootstrap | A root is a folder Terraform applies on its own (here: the bootstrap, staging and production). A module is shared code the roots call. The bootstrap creates what the others need, and is applied by an administrator. |
| Provider: azurerm, azuread, azapi, github | The plugins Terraform uses to talk to Azure (azurerm), to Entra ID (azuread), to Azure APIs azurerm does not cover yet (azapi), and to GitHub (github). A provider alias, such as `azurerm.staging`, is the same plugin signed in to another subscription. |
| LLM (large language model), LLMOps, RAG (retrieval-augmented generation) | LLM: a model that generates text from instructions. LLMOps: running LLM features like any other software, with versioned prompts, evaluation gates and releases. RAG: searching documents for the passages relevant to a question and giving only those to the model. |
| CI (continuous integration), CLI (command-line interface) | CI: checking and shipping every change automatically. CLI: here the Azure CLI, `az`. |
| Subscription, tenant, landing zone | A subscription is Azure's unit of billing, quota and policy; a tenant is the Entra ID directory several subscriptions share. A landing zone is what a subscription needs before any workload runs in it: here its network, its guardrails and its roles. |
| Virtual network, subnet, delegation | A private network in Azure, split into subnets. A delegated subnet is handed to one service (Container Apps, API Management, GitHub), which places its own machines in it. |
| NSG (network security group) | The firewall rules of a subnet: which traffic may enter or leave. |
| NAT (network address translation) gateway | Gives the machines of a subnet one fixed public address for outbound traffic, and accepts no inbound connection. |
| Private endpoint, DNS (domain name system) zone | A private endpoint gives a service an address inside the network. A private DNS zone makes the service's usual name resolve to that address from inside the network, so code and tools need no special address. |
| IP (internet protocol) address | The numeric address of a machine on a network, public or private. |
| GitHub-hosted runner with Azure private networking, runner group | A machine GitHub runs for a job, whose network interface GitHub places in your subnet. A runner group is the named set of such runners a workflow asks for (`llmops-staging`, `llmops-production`); a network configuration ties the group to the subnet. |
| Azure Policy, Deny effect | Rules Azure checks on every request to its API. With the Deny effect, a request that breaks the rule is refused, whoever sends it. |
| Conftest, Rego | Conftest runs rules written in Rego, a policy language, against a file: here the JSON (JavaScript object notation) form of each Terraform plan. |
| Microsoft Foundry, project, deployment | Azure's service for hosting models (resource kind `AIServices`). A project groups evaluations; the safety evaluators run in it. A deployment is one model at one fixed version, under a name the code uses: `chat`, `embedding`, `judge`, and `chat-candidate` while an upgrade is compared. |
| Content filter (RAI policy) | Foundry's filter on each deployment's prompts and completions. RAI (responsible AI) policy is its name in Azure's API. |
| Azure AI Content Safety, Prompt Shields, harm categories | A separate service that scores text. Prompt Shields detects attacks: in the user's prompt (jailbreak) and in documents (indirect attack). The harm categories are hate, sexual, violence and self-harm, each scored on a severity scale. |
| Azure AI Search, semantic ranker | The search service that stores the document chunks and their vectors; the semantic ranker re-orders results with a language model. |
| Azure API Management (APIM), policy, v2 tier | A managed API gateway; a policy is the XML (extensible markup language) program it runs on every request. Standard v2 is the lowest tier with both the LLM policies and virtual network integration. |
| Application Insights, Log Analytics | Azure's application telemetry service, and the log store behind it. |
| Azure Container Apps, internal environment, revision | A service that runs containers without managing servers. An internal environment has only a private address, in your subnet. Each release is a new revision; traffic can be split between revisions. |
| ACR (Azure Container Registry) | Azure's registry for container images, shared by both environments. |
| Entra ID, app registration, app role | Microsoft's identity service. An app registration represents one environment's API; an app role (`Assistant.Ask`) is the permission a client must be assigned to get a token for it. |
| Managed identity, federated credential | An identity with no password. A federated credential lets a managed identity accept GitHub's sign-in for one exact subject. |
| OIDC (OpenID Connect), subject | GitHub proves which repository and GitHub environment a run comes from with a short-lived OIDC token; its subject (`sub`) names them. Entra ID exchanges a token with the expected subject for an Azure token. |
| GitHub environment, ruleset, CODEOWNERS | A GitHub environment is a named gate with rules: which branches may use it, who must approve. A ruleset protects a branch: here, review and passing checks before anything merges into `main`. CODEOWNERS names who must approve changes to which paths. |
| RBAC (role-based access control), ABAC (attribute-based access control) condition | RBAC: a role granted to an identity on one scope. An ABAC condition narrows a role further, here to "only these roles may be assigned". |
| ARM (Azure Resource Manager) | Azure's management API: creating, changing and reading resources, as opposed to using them. It stays public, behind Entra ID. |
| GUID (globally unique identifier), URI (uniform resource identifier) | A GUID is the fixed ID of a built-in role, a policy, a tenant or a client application. An API's URI, `api://<client ID>`, names it in token requests. |
| SKU (stock keeping unit), SLA (service-level agreement), GA (generally available) | Azure's name for a tier; the availability Microsoft commits to for a tier; and a feature out of preview. |
| SAS (shared access signature), GZRS (geo-zone-redundant storage) | A signed storage URL that grants access without Entra ID, switched off here; and storage copied across three zones and to a second region. |
| AMPLS (Azure Monitor Private Link Scope) | What private ingestion into Log Analytics and Application Insights requires; not created here (§8). |
| REST (representational state transfer) API | An HTTP API addressed by resource; Content Safety's and GitHub's are used here. |
| TFLint, Trivy | A Terraform linter (with Azure rules) and a misconfiguration scanner. Accepted Trivy findings are inline comments with their reason. |

---

## 1. Who this is for

| You are… | This tier fits when… | Look beyond it when… |
|---|---|---|
| A regulated team whose security policy forbids public endpoints for data services | You can run GitHub-hosted runners with Azure private networking, and one region is enough | You need several regions, or a hub network with a central firewall and on-premises connectivity (§9) |
| A platform team giving each environment its own subscription | One repository owns the assistant, and an administrator applies the bootstrap | Many repositories share the platform: management groups and a platform repository (§9) |
| A model-risk or compliance function that approves releases | You want its approval as a GitHub environment, and its ownership of the evaluation files enforced by CODEOWNERS | You need ticketed approvals linked to a change system (§8) |

At the Scale-up tier, every service has a public endpoint protected by Entra ID, and both environments share one subscription. Choose Scale-up if that is acceptable: this tier costs more (Premium registry, Standard v2 gateways, NAT gateways, private endpoints) and needs a GitHub organisation owner.

---

## 2. Infrastructure at a glance

```mermaid
flowchart TB
  subgraph GH[GitHub · settings applied by the bootstrap]
    RG[runner groups<br/>llmops-staging · llmops-production]
    ENVS[8 environments<br/>model-risk · production: reviewers]
  end
  subgraph SH[shared subscription · administrators only]
    ST[(Terraform state)]
    IDS[9 identities]
    CR[(registry · Premium<br/>public access off)]
  end
  subgraph ENV[staging subscription · production subscription · same modules]
    subgraph NET[rg-…-network · landing zone · administrators only]
      RUN[snet-runners<br/>NAT · fixed address]
      PE[snet-endpoints<br/>private endpoints]
      DNS[private DNS zones]
      POL[Azure Policy · Deny]
    end
    subgraph APPRG[rg-… · tf-apply-env]
      APIM[API Management · snet-gateway<br/>token check · Content Safety · limits]
      F[Foundry · chat · embedding · judge]
      CS[Content Safety]
      S[AI Search]
      APP[container app · snet-apps<br/>internal · Entra ID sign-in]
      L[(Log Analytics<br/>Application Insights)]
    end
  end
  RG -->|jobs run in| RUN
  RUN --> PE
  PE --> APIM & S & APP & CR
  APP -->|runtime identity| APIM & S
  APIM -->|its own identity| CS & F
  APP --> L
  APIM --> L
```

| Root | Applied by | Contains |
|---|---|---|
| `infra/bootstrap` | An administrator, by hand (§6.2) | **Shared subscription:** state storage (imported) and its three containers, its access logs; the `shared` resource group; 7 pipeline identities with their federated credentials, 2 runtime identities; the registry and its Deny policy. **Each environment's subscription** (`modules/landing-zone`): 2 resource groups, the network, its security groups, NAT gateway, private DNS zones, the registry's private endpoint, GitHub's network settings, resource provider registrations, 3 Deny policies, the Terraform identities' roles. **Entra ID:** 2 API applications. **GitHub:** 8 environments, variables, the ruleset |
| `infra/environments/staging` | tf-apply-staging, from `main` | One call of `modules/environment`, in the staging subscription |
| `infra/environments/production` | tf-apply-production, from `main`, after a reviewer | The same module, in the production subscription |

---

## 3. Resource walkthrough

### 3.1 `infra/modules/naming`: every name, from two inputs

`name` (default `assistant`) and `unique_suffix` give every resource name and address, such as `apim-assistant-production-k3x9`, the subnet names and the private DNS zones. The bootstrap, the landing zones and both environments call it. A GitHub variable written by the bootstrap, a subnet created by a landing zone and the resource an environment later places in it therefore agree by construction, and the tests check it.

### 3.2 The landing zone: the network every service sits in

Each environment's subscription has two resource groups. `rg-<name>-<env>` holds what the environment root creates. `rg-<name>-<env>-network` holds the network, which only administrators change ([`network.tf`](./infra/modules/landing-zone/network.tf)).

| Subnet | Size (default network `/22`) | Delegated to | Holds | Security group |
|---|---|---|---|---|
| `snet-apps` | `/24` (256 addresses) | `Microsoft.App/environments` | The internal Container Apps environment | Azure's defaults: inside the network, and the load balancer's probes |
| `snet-runners` | `/24` | `GitHub.Network/networkSettings` | GitHub-hosted runners, one address per concurrent job | Every inbound connection refused |
| `snet-endpoints` | `/25` (128) | — | Private endpoints: Foundry, Content Safety, Search, the gateway, the registry | HTTPS from inside the network only |
| `snet-gateway` | `/25` | `Microsoft.Web/serverFarms` | API Management's outbound integration | Outbound HTTPS to Azure Key Vault allowed explicitly (§8) |

The sizes leave room: Container Apps' workload profiles and API Management v2 each need at least a `/27`; GitHub needs one address per concurrent job, plus the five Azure reserves in every subnet. Two `/24`s let a large pull request's evaluation, the red team and a canary run at the same time. The address spaces default to `10.40.0.0/22` (staging) and `10.41.0.0/22` (production): change `address_spaces` before the first apply if they overlap a network you will connect.

**No implicit way out.** Every subnet has `default_outbound_access_enabled = false`: no machine gets Azure's unpredictable default outbound address. The runners leave through a NAT gateway with one static address ([`runners.tf`](./infra/modules/landing-zone/runners.tf)), which you can add to GitHub's IP allow list or your firewalls; the bootstrap prints it (`runner_egress_ips`). Container Apps and API Management manage their own outbound access on their delegated subnets.

**Private DNS.** Six zones, linked to the network: `privatelink.cognitiveservices.azure.com`, `privatelink.openai.azure.com` and `privatelink.services.ai.azure.com` (Foundry, Content Safety), `privatelink.search.windows.net`, `privatelink.azure-api.net` (the gateway) and `privatelink.azurecr.io` (the registry). Inside the network, `<service>.openai.azure.com` resolves to its private endpoint, so the pipeline uses the same addresses as anywhere else. The Container Apps environment's zone is named after its generated domain, so the environment root creates it ([`app.tf`](./infra/modules/environment/app.tf)).

**What the environment root may do with it.** tf-apply-`<env>` has Reader on the network group and a custom role, *network joiner*, limited to three actions: join a subnet, join the network, join a private DNS zone. It can place a private endpoint, integrate API Management or Container Apps, and link the app's zone. It cannot change a subnet, a security group, a route or another zone's records.

### 3.3 The gateway's content check

Before any screened model call, the policy ([`policies/llm.xml.tftpl`](./infra/modules/environment/policies/llm.xml.tftpl)) calls Azure AI Content Safety through its private endpoint, with the gateway's own identity. Screened deployments: `chat` and `chat-candidate`, the ones that answer users. The judge must read harmful answers to score them, and an embedding generates nothing.

1. **Split the message.** The assistant's prompt ([`prompts/answer.yaml`](../../../pipelines/llmops/enterprise/prompts/answer.yaml)) puts the retrieved chunks in a `Sources:` block and the question in a `Customer question:` block. The policy finds them by these markers; a message without both is screened whole as the user's prompt. The pipeline's `tests/test_prompts.py` fails if the markers change.
2. **Refuse what cannot be read whole.** Content Safety reads at most 10,000 characters per text; the assistant's message is far below that (a 1,000-character question, five chunks of at most 1,200). A longer message gets 413: a text cut to fit would be screened only in part.
3. **Prompt Shields** (`text:shieldPrompt`, API version `2024-09-01`): the question as the user's prompt, the sources as a document. An instruction planted in a document is caught as an indirect attack.
4. **Harm categories** (`text:analyze`, API version `2023-10-01`): hate, sexual, violence and self-harm on the **whole message**, question and sources together, so no text escapes them by where it sits. Refused from severity `content_safety.harm_severity` (default 4, medium, the deployments' own threshold).
5. **Verdict.** A detected attack or harm returns HTTP 400 with the code `content_filter` and the inner code `GatewayContentSafety`, the shape of a model content-filter error, so the assistant handles both the same way. If Content Safety does not answer, the call is refused with 503, never let through unscreened.

This is a layer in front of each deployment's content filter (§3.7), not a replacement: the filter still reads every prompt and completion.

### 3.4 Why Terraform runs on standard runners

The Terraform jobs run on GitHub's standard runners, not on the private runner groups. Terraform only talks to ARM and to the state account, both public and both Entra ID only. No job in the Terraform workflow reaches a private endpoint: the data planes (Search indexes, model calls, the app) are the pipeline's, on the runner groups. This keeps the infrastructure workflow independent of the network it manages: a broken runner configuration cannot block the change that repairs it.

The consequence is that the state account keeps a public endpoint (Entra ID only, keys and SAS off, every access logged). §8 and §9 describe the alternative.

### 3.5 `infra/bootstrap`: what nobody else may change

| File | Creates | Why here |
|---|---|---|
| [`providers.tf`](./infra/bootstrap/providers.tf) | The default `azurerm` provider on the shared subscription; aliases `azurerm.staging` and `azurerm.production`; azapi, azuread, github | One apply covers three subscriptions; a provider cannot vary across one module block's instances, so the landing zone is called twice |
| [`state.tf`](./infra/bootstrap/state.tf), [`audit.tf`](./infra/bootstrap/audit.tf) | The state account (adopted with `import`), containers `tfstate`, `tfstate-staging`, `tfstate-production`, a delete lock; every read, write and delete on its blobs logged to workspace `log-<name>-tfstate` (90 days) | One container per root lets one role per container keep staging's identity out of production's state; the logs live where only administrators write |
| [`main.tf`](./infra/bootstrap/main.tf) | The `shared` resource group; both landing zones; the 9 identities; one federated credential per pipeline identity | Identities live in `shared`, where the apply identities have only Reader, so none can change its own trust |
| [`iam.tf`](./infra/bootstrap/iam.tf) | Roles on the state and the `shared` group; the role condition the landing zones apply | The apply identities cannot grant these |
| [`registry.tf`](./infra/bootstrap/registry.tf) | ACR Premium, zone redundant, public access disabled with no trusted-service bypass, admin user and anonymous pull off; AcrPush and Reader for deploy-staging, AcrPull for each runtime identity; a Deny policy on public registries in the shared subscription | Premium is the tier with private endpoints; built once in staging, pulled by digest in both |
| [`api.tf`](./infra/bootstrap/api.tf) | One Entra ID application per environment, with the `Assistant.Ask` app role, assignment required | Creating applications needs Entra ID rights no pipeline identity has |
| [`github.tf`](./infra/bootstrap/github.tf) | 8 GitHub environments, their branch rules and reviewers; repository and environment variables; the `main` ruleset with code-owner review | These settings decide who can become which identity |
| [`services.tf`](./infra/bootstrap/services.tf) | Resource provider registrations in the shared subscription | Subscription-level: no pipeline identity has rights there |

### 3.6 `infra/modules/environment`: one environment

Each root reads the bootstrap's identities and registry with a provider alias, `azurerm.shared`, and passes them to the module as `var.shared`. The module itself has one provider: the environment's subscription.

| File | Creates | Settings that matter |
|---|---|---|
| [`network.tf`](./infra/modules/environment/network.tf) | Private endpoints for Foundry (3 zones), Content Safety, Search and the gateway, each registered in its zone | In the landing zone's `snet-endpoints`; approved on creation, since both sides belong to the same identity |
| [`foundry.tf`](./infra/modules/environment/foundry.tf) | Foundry resource and project; deployments `chat`, `embedding`, `judge`, and `chat-candidate` when set; content filter `assistant` | Public access off, network rule Deny, no bypass; keys off; every version pinned with `NoAutoUpgrade` |
| [`content_safety.tf`](./infra/modules/environment/content_safety.tf) | Azure AI Content Safety, standard tier (`S0`) | Public access off, keys off; only the gateway's identity has a role on it |
| [`search.tf`](./infra/modules/environment/search.tf) | Azure AI Search | Public access off, no bypass; keys off; semantic ranker; replicas per environment |
| [`gateway.tf`](./infra/modules/environment/gateway.tf), [`policies/llm.xml.tftpl`](./infra/modules/environment/policies/llm.xml.tftpl) | API Management Standard v2, integrated with `snet-gateway`; the `llm` API, its policy, the backend, the Application Insights logger and diagnostic | No subscription key; public endpoint off after the first apply (§6.4) |
| [`app.tf`](./infra/modules/environment/app.tf) | Internal Container Apps environment in `snet-apps` (Consumption workload profile, public access `Disabled`), its private DNS zone (`*` and `@` to its private address), the app in multiple-revision mode, its Entra ID sign-in (azapi) | The release script owns image, settings and traffic after the first apply (§3.8) |
| [`monitoring.tf`](./infra/modules/environment/monitoring.tf) | Log Analytics workspace (30 days), Application Insights | Entra ID only; public ingestion (§8) |
| [`iam.tf`](./infra/modules/environment/iam.tf) | Every role on the environment's resources (§4) | Only roles in the bootstrap's `grantable_role_ids` |
| [`budget.tf`](./infra/modules/environment/budget.tf) | Monthly budget alert on the group | An alert, not a cap: the caps are the gateway's limits |

**The two environments.** They differ only in size:

| Setting | Staging | Production | Why |
|---|---|---|---|
| Gateway tier | Standard v2 | Standard v2 | Basic v2 has no virtual network integration; staging must be as private as production |
| Search replicas, semantic ranker | 1, free tier | 2, standard | Two replicas give Search's read SLA; staging stays under the free 1,000 semantic queries a month |
| Container replicas | 0 to 2 | 1 to 5 | Staging scales to zero; production never makes a user wait for a cold start |
| CI token limit | 60,000 / minute, 100 million / month | 40,000 / minute, 10 million / month | Staging carries every pull request's evaluation and the weekly red team: about 20 merged pull requests a month at the pipeline's estimate |
| App token limit | 20,000 / minute, 5 million / month | 60,000 / minute, 30 million / month | Staging's app answers the canaries and the red team's attacks |
| `chat_candidate` | Set while an upgrade is compared | Never (a validation refuses it) | The candidate is compared in staging only (§7) |
| Traces written | none | 2 % of answers | Traces are personal data; staging serves only the pipeline |
| Budget alert | 300 | 900 | Example values (§6, "Values to replace") |

### 3.7 API Management: the one door to the models

The policy runs on every request to `/llm/…`:

1. **Who.** `validate-azure-ad-token` accepts only a token from this tenant, for the `https://cognitiveservices.azure.com` audience, obtained by a listed client: the environment's runtime identity, its CI identity, and `extra_gateway_clients`. Anything else gets 401.
2. **Is it safe to send.** The content check of §3.3, for the deployments that answer users.
3. **How much.** `llm-token-limit`, with one counter per client application. Prompt tokens are estimated *before* the call, so a request over the limit gets 429 with `Retry-After` and never reaches the model. Limits per minute and per month are set per caller class (app, CI, other) in each environment's `main.tf`.
4. **What it cost.** `llm-emit-token-metric` sends prompt, completion and total tokens per caller and per operation to Application Insights. The diagnostic logs no request or response body and no client IP address.
5. **On to Foundry.** Any `api-key` header is removed, and the gateway signs in to Foundry with its own managed identity, through Foundry's private endpoint.

Only three routes exist: chat completions and embeddings on the v1 API (the assistant), and chat completions on the deployment route (the evaluation library's judges). Everything else is 404 at the gateway.

**The models and the content filter.** Each deployment is pinned (`NoAutoUpgrade`): `chat` (default `gpt-5-mini` 2025-08-07), `embedding` (`text-embedding-3-small` 1, 1,536 dimensions, which must match the pipeline's `index/config.yaml`) and `judge` (`gpt-5.1` 2025-11-13). `chat` and `chat-candidate` use the content filter `assistant`, based on `Microsoft.DefaultV2` but stating every filter, so a change to Microsoft's default never changes this assistant silently:

| Filter | Applies to | Setting |
|---|---|---|
| Hate, sexual, violence, self-harm | Prompt and completion | Blocked from **Medium** severity |
| Jailbreak | Prompt | Blocked |
| Indirect attack (instructions hidden in a retrieved document) | Prompt | Blocked |
| Protected material: text, code | Completion | Blocked |

The `judge` keeps Microsoft's default filter: it must be able to score a bad answer rather than be blocked by it.

### 3.8 The container app: who owns what

| Part | Owner | Why |
|---|---|---|
| Image, settings (`SEARCH_INDEX` among them), revision name, traffic | The pipeline's release script, after the first apply (`ignore_changes`) | A release is a revision: image, index and settings move, and roll back, together |
| Everything else: identity, registry, ingress, scale limits, probes, sign-in | Terraform | Reviewed like code; never undone by a release |

The app's ingress is "external" to its environment, which is itself internal: the app answers anywhere in the network (the runners, for the canary and the red team), never on the internet. Container Apps' built-in authentication accepts only tokens for the environment's own API application, from its CI identity plus `extra_api_clients`. Every path except `/healthz` returns 401 without one.

Console logs go through an Azure Monitor diagnostic setting into the `ContainerAppConsoleLogs` table, which the trace evaluation reads. The legacy `log-analytics` destination writes with the workspace's shared key, which is switched off here, through an API whose support ended on 14 September 2026.

---

## 4. Security model: identities, access, and what Azure refuses

Each GitHub environment unlocks at most one identity, because each identity's only federated credential names that environment. No identity trusts a branch or `pull_request` subject.

| GitHub environment | Branches | Reviewers | Identity | Can |
|---|---|---|---|---|
| `infra-plan` | any | — | tf-plan | Reader on the state and `shared` groups, and on both groups of each environment; read the two environment state containers. Plans with `-lock=false` |
| `infra-staging` | `main` | — | tf-apply-staging | Contributor and bounded role admin on `rg-…-staging`; Reader and network joiner on `rg-…-staging-network`; Reader on `shared`; write `tfstate-staging` |
| `infra-production` | `main` | required, not the person who started the run | tf-apply-production | The same, in the production subscription |
| `evaluation` | any | — | ci-staging | Build and query staging's indexes; call staging's gateway and the safety evaluators; call staging's API; read the app and the logs |
| `staging` | `main` | — | deploy-staging | Push images; new revisions and traffic on staging's app |
| `model-risk` | `main` | `model_risk_reviewers`, not the person who started the run | none | An approval, nothing more: the pipeline's release waits for it |
| `evaluation-production` | `main` | — | ci-production | ci-staging's rights, in production |
| `production` | `main` | `production_reviewers`, not the person who started the run | deploy-production | New revisions and traffic on production's app |

`AZURE_SUBSCRIPTION_ID` exists only as an environment variable, in the environments that act on one: a job with no environment has no subscription to sign in to.

**Bounded role admin.** Each tf-apply identity must grant roles to the identities it wires up, but must never be able to grant itself Owner. So it holds *Role Based Access Control Administrator* with an ABAC condition: it may create or delete only assignments of the ten roles in `grantable_role_ids`. The bootstrap refuses to list Owner, User Access Administrator, RBAC Administrator or Contributor there, and a test checks it.

**The network is not the environment's.** tf-apply-`<env>` can attach to the network but not change it (§3.2). Opening the network means changing the bootstrap.

**What Azure refuses, whoever asks.** Built-in Azure Policy definitions, assigned with the Deny effect ([`policy.tf`](./infra/modules/landing-zone/policy.tf), [`registry.tf`](./infra/bootstrap/registry.tf)):

| Assignment | Subscription | Refuses |
|---|---|---|
| `ai-network` (`037eea7a-…`) | staging, production | An Azure AI Services or Search resource with public network access and no Deny network rule |
| `ai-local-auth` (`71ef260a-…`) | staging, production | An Azure AI Services or Search resource with keys enabled |
| `apps-network` (`8b346db6-…`) | staging, production | A Container Apps environment outside a virtual network |
| `registry-private` (`0fdf0491-…`) | shared | A container registry with public network access |

They apply to the environment root, to an administrator in the portal and to any future module alike. The landing zone's `deny_policies` input can leave them off, for a subscription shared with workloads that need public services; the bootstrap does not expose it, so they are on.

**Checked on every plan.** [`policy/terraform.rego`](./policy/terraform.rego) runs in Conftest on each root's plan, before anyone approves it. It denies: a public Foundry, Content Safety or Search resource; a Container Apps environment that is not internal; API Management not integrated with the network; keys enabled on any service; a subscription key on the gateway's API; a deployment that upgrades itself; a role outside the allowed list; ingress that accepts HTTP; a resource without the `managed-by` and `stack` tags. The gateway's public endpoint is only a warning, because a new environment's first apply needs it (§6.4). Azure Policy enforces some of the same rules again at the API; the plan check reports them earlier, with Terraform's addresses.

**Pull requests.** A pull request can use only `infra-plan` (read-only) and `evaluation` (staging's CI identity). GitHub gives no OIDC token to forks. Production identities accept `main` only.

**Administrators.** Every environment sets `can_admins_bypass = false`, so an administrator cannot skip production's or model risk's reviewers from the GitHub interface. An administrator can still change the bootstrap; that is the boundary this tier accepts.

| Runtime identity | Can |
|---|---|
| runtime-`<env>` (the container app) | Search Index Data Reader on its environment's search service; pull from the registry; call its gateway, which accepts its client ID. **No role on Foundry.** |
| The gateway's own identity | Cognitive Services OpenAI User on Foundry; Cognitive Services User on Content Safety; Monitoring Metrics Publisher on Application Insights |

---

## 5. Repository contract

| Item | Where it comes from |
|---|---|
| Repository variables `AZURE_TENANT_ID`, `AZURE_LOCATION`, `AZURE_NAME`, `AZURE_UNIQUE_SUFFIX`, `TF_STATE_STORAGE`, `SHARED_SUBSCRIPTION_ID`, `STAGING_SUBSCRIPTION_ID`, `PRODUCTION_SUBSCRIPTION_ID`, `API_CLIENT_ID_STAGING`, `API_CLIENT_ID_PRODUCTION` | Written by the bootstrap; read by [`_root.yml`](./.github/workflows/_root.yml) as `ARM_*` and `TF_VAR_*` |
| Repository variables `ACR_LOGIN_SERVER`, `CHAT_DEPLOYMENT`, `EMBEDDING_DEPLOYMENT`, `JUDGE_DEPLOYMENT`, `JUDGE_IS_REASONING_MODEL` | Written by the bootstrap; read by the pipeline |
| `AZURE_CLIENT_ID` in each of the 7 GitHub environments that unlock an identity | Written by the bootstrap: the one identity that environment unlocks |
| Environment variables `AZURE_SUBSCRIPTION_ID`, `RESOURCE_GROUP`, `CONTAINER_APP_NAME`, `GATEWAY_URL`, `SEARCH_ENDPOINT`, `AZURE_AI_PROJECT_ENDPOINT`, `API_SCOPE`, `RUNTIME_CLIENT_ID`, `TRACE_SAMPLE_RATE`, `LOG_ANALYTICS_WORKSPACE_NAME` | Written by the bootstrap into `infra-staging`, `evaluation` and `staging` (staging's values), and into `infra-production`, `evaluation-production` and `production` (production's) |
| Runner groups `llmops-staging`, `llmops-production` | Created by an organisation owner (§6.3); their names are fixed in the pipeline's workflows |
| GitHub environment names | Fixed: they are part of the trusted subjects. Renaming one means changing `github.tf` and re-applying the bootstrap |
| Check names in the ruleset | `required_checks` in the bootstrap: `Lint & tests`, `Index (build and retrieval gate)`, `Evaluation gate` and `terraform-ok`. Rename a job, rename it there |
| Sizes, limits and contacts | Each environment's `main.tf`, reviewed like code; the contacts are example values (§6, "Values to replace") |

None of these is a secret.

---

## 6. One-time setup

### 6.1 The state account (an administrator, once)

Needs **Owner** (or User Access Administrator plus Contributor) on the three subscriptions, an Entra ID role that can register applications (such as **Application Developer**), and admin rights on the GitHub repository.

```bash
az login
az account set --subscription "<shared subscription id>"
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

Copy [`infra/bootstrap/terraform.tfvars.example`](./infra/bootstrap/terraform.tfvars.example) to `terraform.tfvars` and fill it in:
- the three subscription IDs (they must differ);
- the repository's numeric IDs and the unique suffix;
- the production and model-risk reviewers' numeric GitHub IDs or teams;
- the organisation's numeric ID, `github_business_id`, read with:

```bash
gh api graphql -f query='{ organization(login: "<organisation>") { databaseId } }'
```

The GitHub provider uses your own sign-in; no CI job ever holds a token that can change these settings.

```bash
export GITHUB_TOKEN="$(gh auth token)"
```

```bash
terraform -chdir=infra/bootstrap init -backend-config="storage_account_name=<state account>"
```

```bash
terraform -chdir=infra/bootstrap apply
```

Role assignments and policy assignments can take a few minutes to take effect after the apply.

### 6.3 GitHub's side of the runners (an organisation owner, once)

The GitHub provider cannot create a hosted network configuration or a hosted runner group, so this part is done in GitHub's settings. For each environment:

1. Read the ID GitHub asks for:

   ```bash
   terraform -chdir=infra/bootstrap output -json runner_network_settings_ids
   ```

2. In the organisation's settings, **Hosted compute networking** → **New network configuration** → **Azure private network**, and paste that environment's ID.
3. In **Actions** → **Runner groups**, create `llmops-staging` (or `llmops-production`) with GitHub-hosted runners on that network configuration. Open it to this repository only, and limit `llmops-production` to the pipeline's `llm-ci-cd.yml` and `trace-eval.yml`.

If a job waits forever for a runner, check the network configuration's status in the same page, and that `snet-runners` still has its security group and NAT gateway.

### 6.4 A new environment's first apply: the gateway in two steps

Azure refuses to create an API Management Standard v2 instance with its public endpoint already disabled; it accepts disabling it only once the gateway's private endpoint exists. So, for a new environment only:

1. Set `public_network_access = true` in that root's `gateway` block, and merge. Conftest warns, and the apply creates the gateway, then its private endpoint.
2. Set it back to `false`, and merge. The apply disables the public endpoint.

The root's output `gateway_public_network_access` must read `false` afterwards. Every other service is created private from the start.

### 6.5 Variables

There is nothing else to copy. The bootstrap wrote every repository and environment variable that both workflows read (§5, and the pipeline README §5), with values from the naming module. Its outputs show the federated subjects, to compare with a failing run's `sub` claim.

Check that the region offers the three models, Content Safety's Prompt Shields, the safety evaluators, the semantic ranker and API Management Standard v2, and that each environment's subscription has quota:

```bash
az cognitiveservices model list --location swedencentral \
  --query "[?model.name=='gpt-5-mini' || model.name=='gpt-5.1' || model.name=='text-embedding-3-small'].{name:model.name, version:model.version}" -o table
```

Microsoft's retirement dates move; check them before you deploy.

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
| Compare a new chat model version | Set `chat_candidate` in staging's `main.tf` and merge; the pipeline's model-upgrade workflow compares it with `chat` (pipeline README §3.6). When the upgrade is decided, change `models.chat` in both roots, staging first, and set `chat_candidate` back to `null` |
| Change the embedding model | Change `models` and the pipeline's `index/config.yaml` in the same pull request: every vector changes |
| A caller hits 429 | Read the gateway's token metrics per caller in Application Insights. Raise the limit in that environment's `token_limits` in a pull request, or find the loop |
| Answers refused with `GatewayContentSafety` | Read the gateway's logs for the request: an attack or a harm score at or above `content_safety.harm_severity`. Lower the threshold only through model risk |
| 503 `content_safety_unavailable` | Content Safety did not answer within 10 seconds: check its private endpoint and the gateway identity's role. The gateway refuses rather than skip the check |
| Add a client that may call the models | Add its client ID to `extra_gateway_clients`; it shares the `other` limit, and it must reach the gateway from inside the network |
| Add a client that may call the assistant's API | Assign it the `Assistant.Ask` role on that environment's API application, and add its client ID to `extra_api_clients` |
| Change reviewers | Change `production_reviewers` or `model_risk_reviewers` in the bootstrap's `terraform.tfvars`, and have an administrator apply the bootstrap |
| Reach a service by hand | From a machine in the network, or through a job on the runner group. The services' names resolve only there |
| A plan shows the container app's image or settings changing | It should not: those are ignored after the first apply. If it does, someone removed an `ignore_changes` entry |
| An apply is refused with a policy error | The request broke a Deny assignment (§4). The plan check should have caught it first: fix the code, not the policy |
| A federated sign-in fails | Compare the run's `sub` claim with the bootstrap's `federated_subjects` output; the job's `environment:` must be the one its identity trusts |

---

## 8. Design decisions, trade-offs, and departures from the design

| Decision | Alternative | Why this one |
|---|---|---|
| A subscription per environment, plus a shared one | One subscription, resource groups apart | Quotas, policies, budgets and administrator rights stop at a subscription; a mistake in staging cannot reach production |
| The network in the bootstrap, applied by an administrator | The environment root creates its own network | The network is the security boundary: an identity that could change it could open it. The environment root may only join it |
| Built-in Azure Policy with Deny, plus Conftest on the plan | Either one alone | Azure Policy refuses a bad request from anyone, at the API; Conftest refuses it earlier, in the pull request, with Terraform's addresses, and covers rules Azure has no built-in for (subscription keys, model upgrades, tags) |
| One identity per GitHub environment, trusted only from it | Identities trusted from `ref:refs/heads/main` | An environment trust adds the environment's own rules (branches, reviewers), so the gate and the identity cannot drift apart |
| Model risk as a GitHub environment with no identity | A label, or a ticket | An environment's reviewers are enforced by GitHub, cannot be bypassed by an administrator, and are written in the bootstrap |
| Keyless gateway: Entra ID tokens only | Subscription keys, with OAuth on top | Every caller is an Azure workload with a managed identity, and a key would be the only secret in the system. The trade-off: callers are told apart by client application |
| The app has no Foundry role | The app calls Foundry directly | If the app could reach Foundry, the content check, the limits and the metrics could be bypassed by a code change |
| Content filter stating every filter, and Content Safety at the gateway | Either one alone | The filter reads the whole prompt and the completion; Content Safety reads the sources as documents and refuses before any model token is spent |

**Where this build departs from the [LLMOps design](../../../../docs/catalog/llmops-design.md#84-enterprise-where-the-implementation-differs-from-this-design) (§8.4 there lists the pipeline's too), and why:**

| Design | Built | Why |
|---|---|---|
| API Management's built-in `llm-content-safety` policy | Two `send-request` calls with `authentication-managed-identity` | The built-in policy reaches Content Safety through a backend whose credentials must be a managed identity. Neither azurerm 5.16 nor any API Management schema in azapi 2.14 can set a managed identity on a backend. `send-request` is GA and makes the same two calls. The cost: the policy splits the message by the prompt's markers itself (§3.3) |
| The gateway private from its first apply | Public endpoint on for a new environment's first apply, off from the second (§6.4) | Azure refuses to create a Standard v2 gateway with public access disabled |
| GitHub's runner network configuration as code | Created by an organisation owner (§6.3) | The GitHub provider 6.13 has no resource for a hosted network configuration, and its runner group resource cannot attach one |
| Private ingestion for logs and metrics | Log Analytics and Application Insights on their public endpoints, Entra ID only, local authentication off | Private ingestion needs an AMPLS, whose private DNS zones are global to every network that uses them: it belongs to a hub network, which this tier does not own (§9) |
| Secrets in Azure Key Vault | No Key Vault | Nothing here is a secret: every identity is managed, every service keyless. A vault with nothing in it is one more thing to secure. The gateway's outbound rule to Key Vault is API Management's own dependency, not a vault of this stack |
| The state behind a private endpoint | Public endpoint, Entra ID only, keys and SAS off, every access logged | The bootstrap is applied from an administrator's machine and Terraform runs on standard runners (§3.4); see §9 |
| Customer-managed keys | Microsoft-managed keys, infrastructure encryption on the state | A customer-managed key needs a Key Vault and makes the data unreadable if the key is lost; this stack holds no data that requires it |

Accepted Trivy findings are written inline, with their reason, next to the resource ([`state.tf`](./infra/bootstrap/state.tf)).

---

## 9. What lies beyond this tier

- **A hub network:** a central firewall, on-premises connectivity, and the AMPLS for private log ingestion, shared by every workload's network through peering.
- **The state behind a private endpoint:** the Terraform jobs on a private runner group, and a way into the network for administrators (a jump host or a point-to-site connection).
- **Several regions:** a second landing zone per environment, and API Management Premium v2 with gateways in each region.
- **Management groups and a platform repository:** policies assigned once for every subscription, landing zones requested by teams rather than written per stack.
- **Per-team or per-user limits and chargeback:** gateway products per team, or a user identifier the gateway can trust.
- **Ticketed approvals:** a custom deployment protection rule on `production` that checks a change ticket.

---

## 10. Validation and known limitations

**Validated:**
- `terraform fmt`, `terraform validate` (every root and module, against the locked providers) and `terraform test` pass:
  - bootstrap 18/18;
  - landing zone module 8/8;
  - environment module 19/19;
  - staging 3/3 and production 2/2.

  The tests run against mock providers, with no Azure, Entra ID or GitHub account. Among them: nothing in an environment is public; every service has a private endpoint; the gateway screens with Content Safety and its harm check reads the whole message; subnet sizes; the three Deny policies.
- `conftest verify`: 16/16 tests of the plan policy, each rule with a passing and a failing plan.
- TFLint (azurerm ruleset) and Trivy report no findings beyond the accepted ones (§8).
- The rendered gateway policy is well-formed XML with its expressions masked, its inbound steps in order. azurerm sends it unescaped (`rawxml`).
- Every resource attribute was checked against the provider schemas of azurerm 5.16, azuread 3.10, azapi 2.14 and github 6.13. The policy definition IDs and their `effect` parameter were checked in Microsoft's published definitions; the network requirements against Microsoft's and GitHub's documentation and Microsoft's AI Gateway private connectivity sample.
- Lock files cover Linux, macOS and Windows on amd64, and Linux and macOS on arm64.

**Not executed:** any apply. The Azure-side checks only happen there: quota and region support, the policy assignments, the private endpoints' approval, the gateway's network integration and its two-step public access, the policy accepted by API Management, Content Safety's answers, and GitHub's runners in the subnet.

**Known limitations:**
- The CI identity can call the model deployments directly, through the private network: the safety evaluators need Foundry User, a role with data actions on Foundry. The pipeline's run budget bounds it, and only evaluation environments can use it.
- The content check depends on the prompt's two markers. A message without them is still screened, whole, as the user's prompt; the pipeline's tests fail if the markers change.
- Logs and metrics leave the network over Azure's public endpoints (§8).
- An administrator of the repository and the subscriptions can change the bootstrap. This tier makes the change visible and reviewable; it does not make it impossible.

---

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Checks (fmt, validate, tests, TFLint, Trivy, Conftest policy tests); plans of both roots on pull requests; staging then production on `main`; `terraform-ok` |
| [`.github/workflows/_root.yml`](./.github/workflows/_root.yml) | Plan one root in `infra-plan` and check the plan with Conftest; apply that saved plan in `infra-<env>` |
| [`policy/`](./policy/terraform.rego) | The plan rules and their tests |
| [`infra/bootstrap/`](./infra/bootstrap/main.tf) | State, identities, registry, both landing zones, API applications, GitHub settings; tests |
| [`infra/modules/naming/`](./infra/modules/naming/main.tf) | Every name and address |
| [`infra/modules/landing-zone/`](./infra/modules/landing-zone/main.tf) | One environment's subscription: groups, network, runners' way out, guardrails, roles; tests |
| [`infra/modules/environment/`](./infra/modules/environment/main.tf) | One environment's services; tests |
| [`infra/environments/staging/`](./infra/environments/staging/main.tf), [`infra/environments/production/`](./infra/environments/production/main.tf) | The two roots, their sizes, lock files and tests |
| [`infra/.tflint.hcl`](./infra/.tflint.hcl) | TFLint configuration |
