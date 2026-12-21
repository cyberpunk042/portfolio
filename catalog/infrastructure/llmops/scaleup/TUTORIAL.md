# Tutorial · LLMOps · Scale-up: a RAG assistant in staging and production on Azure, where who can deploy is code

**What you will have at the end.** One GitHub repository holding:

- a retrieval-augmented (RAG) support assistant: its code, its prompt, the documents it answers from, its evaluation questions and thresholds;
- its Terraform code: a bootstrap, one module, two environments;
- three workflows: `llm-ci-cd`, `trace-eval` and `terraform`.

From it, in one Azure subscription, two identical environments, staging and production, each with:

- Azure AI Search, for the document indexes;
- a Foundry resource with three pinned model deployments (`chat`, `embedding`, `judge`) and a written-out content filter;
- API Management as the only route to the models, with token limits per caller;
- the assistant on Container Apps, behind Entra ID sign-in;
- logs, token metrics and a budget alert.

How a change reaches production:

- A pull request builds a fresh document index in staging, checks retrieval, then has the judge score the assistant's answers against the thresholds.
- A merge releases to staging as a revision with no traffic, evaluates it there, promotes it, then builds production's index and waits for a **reviewer who did not start the run** before releasing to production the same way.
- A merge that changes `infra/` applies staging, then production after a reviewer reads production's plan.
- Every day, a sample of yesterday's real answers in production is scored (`trace-eval`).

Each of the seven GitHub environments unlocks exactly one Azure identity. No key, password, client secret or GitHub App key exists anywhere.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/llmops/scaleup/README.md) and the [infrastructure README](./README.md) explain each control and why it exists. This page gives the order to do things in, the command that gives every value, and how to check each step.

**Time and cost.** About three hours the first time; API Management can take a while to create. Fixed costs come from production's API Management (Standard v2) and Azure AI Search (two replicas, standard semantic ranker), and staging's smaller ones; the models are billed by the token, through the limits the gateway enforces. Estimate it in the [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/). Each environment has a budget alert (§2.3). Section 11 removes everything.

**Who does what.**

| Role | Needed for | Rights |
|---|---|---|
| Azure administrator | §4–§6, §11 | **Owner** of the subscription (or User Access Administrator plus Contributor), and an Entra ID role that can register applications, such as **Application Developer** |
| GitHub repository administrator | §2, §6 | **Admin** on the repository: the bootstrap writes its environments, variables and ruleset with this person's token |
| Production reviewers | §7 onward | People listed in `production_reviewers`. A reviewer cannot approve a run they started, and administrators cannot bypass them |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `az`, `gh`, `terraform`, `uv`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| LLM (large language model), LLMOps (large-language-model operations) | The model that writes the answers; the practices that test, ship and watch an LLM feature as reliably as ordinary code. |
| AI (artificial intelligence), Azure AI Search | Azure's search service; here it holds the document indexes. |
| RAG (retrieval-augmented generation), index | The assistant first searches its documents, then answers from what it found. The index is the searchable copy of the documents, with an embedding per passage. |
| Embedding | A list of numbers that represents a passage's meaning, so that similar passages can be found. |
| Microsoft Foundry, deployment, judge | Azure's service for models; one model at one pinned version, under a name; a separate deployment that scores the assistant's answers. |
| Content filter | Foundry's checks on prompts and answers (hate, violence, jailbreak attempts, instructions hidden in a document). |
| API (application programming interface), API Management | The assistant's web interface; Azure's gateway, here the only way to reach the models. |
| Entra ID, tenant, subscription | Microsoft's identity service; your organisation's directory in it; the Azure billing and access boundary. |
| Managed identity, client ID | An Azure identity for a program, with no password; the ID that names it. |
| OIDC (OpenID Connect), federated credential | GitHub gives each run a short-lived OIDC token naming its repository and environment. A federated credential lets Entra ID accept that exact token instead of a secret. |
| ACR (Azure Container Registry), Container Apps, revision | Azure's image registry; its container service; one deployed version of the app, which can receive part or none of the traffic. |
| Repository variable, environment, ruleset | `vars.NAME`; a named gate with its own rules, variables and reviewers; the rules on `main`. |
| Terraform state, root, bootstrap | Terraform's record of what it manages, in Azure Storage; a folder applied as one unit; the root an administrator applies by hand. |
| JSON (JavaScript object notation) | The format of `gh api` and `terraform output -json`. |

---

## 1. Before you start

**GitHub plan.** §2 creates a **private** repository, and the bootstrap gives the production environments **required reviewers**. In a private repository, required reviewers are offered only by GitHub Enterprise Cloud; on GitHub Free, Pro and Team they work in public repositories only. The other settings the bootstrap writes (environments with their branch rules, the `main` ruleset) need GitHub Team or Enterprise Cloud in a private repository. So run it either with GitHub Enterprise Cloud and a private repository, or on any organisation plan, GitHub Free included, with a public repository (`--public` instead of `--private`). A public repository shows the code to anyone; nothing secret is stored in it, because every workflow signs in through OIDC. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| Azure CLI (`az`) | 2.80 or later | [github.com/Azure/azure-cli](https://github.com/Azure/azure-cli) | `az version` |
| Terraform | 1.17.x (the workflows pin 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `uv` | 0.13 | [docs.astral.sh/uv](https://docs.astral.sh/uv/getting-started/installation/) | `uv --version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |

---

## 2. Create the repository and put the code in it

**2.1 Create it, with Actions turned off** until the bootstrap has written the variables the workflows read:

```bash
gh auth login
gh repo create my-org/assistant --private --clone
gh api -X PUT repos/my-org/assistant/actions/permissions -F enabled=false
cd assistant && git branch -M main
```

**2.2 Copy the pipeline and the stack:**

```bash
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
P=../portfolio/catalog
cp -R "$P/pipelines/llmops/scaleup/." .
rm catalog.yaml README.md        # the portfolio's page; write your own README
cp "$P"/infrastructure/llmops/scaleup/.github/workflows/*.yml .github/workflows/
cp -R "$P/infrastructure/llmops/scaleup/infra" .
printf '%s\n' .venv/ reports/ .pytest_cache/ .ruff_cache/ __pycache__/ > .gitignore
uv sync --locked && uv run --locked ruff check . && uv run --locked pytest
```

`infra/` brings its own `.gitignore` for Terraform's files.

**2.3 Replace the example values.** Eight lines end in `# EXAMPLE`; each environment's apply refuses to start while one is left:

```bash
grep -rn '# EXAMPLE' infra/environments
```

| Value, in `infra/environments/staging/main.tf` and `production/main.tf` | What to put |
|---|---|
| `gateway.publisher_name`, `gateway.publisher_email` | Your organisation's name, and a team address: Azure sends API Management notices there |
| `budget.start_date` | The first day of a month, this month or later, as `2027-01-01T00:00:00Z` |
| `budget.contact_emails` | Who receives the budget alert |

Delete each `# EXAMPLE` comment. The sizes in the same files (gateway tiers, replicas, token limits, budget amounts) are starting points, not placeholders.

**2.4 Push it**, before the bootstrap, which turns on the `main` ruleset:

```bash
git add -A
git commit -m "Assistant, pipeline and infrastructure"
git push -u origin main
```

---

## 3. Collect your values

```bash
cat > ~/llmops-scaleup.env <<'EOF'
export TENANT_ID="00000000-0000-0000-0000-000000000000"
export SUBSCRIPTION_ID="00000000-0000-0000-0000-000000000000"
export LOCATION="swedencentral"
export STATE_ACCOUNT="acmeassistanttfstate" # 3–24 lowercase letters and digits, globally unique
export UNIQUE_SUFFIX="k3x9"                 # 4–8 lowercase letters and digits
export REPO="my-org/assistant"
EOF
source ~/llmops-scaleup.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| `TENANT_ID`, `SUBSCRIPTION_ID` | Your directory and subscription | `az account show --query '{tenant: tenantId, subscription: id}'` | Bootstrap inputs; variables `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` |
| `LOCATION` | One region for everything | §4's checks | Bootstrap input `location`; variable `AZURE_LOCATION` |
| `STATE_ACCOUNT` | Terraform's state | You choose it; `az storage account check-name --name "$STATE_ACCOUNT"` | Bootstrap input `state_storage_account`; variable `TF_STATE_STORAGE` |
| `UNIQUE_SUFFIX` | With `name` (`assistant`), gives every resource name and address | You choose it | Bootstrap input `unique_suffix`; variable `AZURE_UNIQUE_SUFFIX` |
| Repository numeric IDs | What the federated credentials trust | `gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | Bootstrap input `github_repository` |
| Production reviewers | Who approves production applies and releases | User: `gh api users/LOGIN --jq .id`. Team: `gh api orgs/ORG/teams/SLUG --jq .id` | Bootstrap input `production_reviewers` |

**Secrets: none.** Every other variable is written by the bootstrap.

---

## 4. Sign in, and check the region

```bash
az login --tenant "$TENANT_ID"
az account set --subscription "$SUBSCRIPTION_ID"
az account show --query '{name: name, id: id, tenant: tenantId}' -o table
az cognitiveservices model list --location "$LOCATION" \
  --query "[?model.name=='gpt-5-mini' || model.name=='gpt-5.1' || model.name=='text-embedding-3-small'].{name:model.name, version:model.version}" -o table
```

The region must offer:

- `gpt-5-mini` `2025-08-07`, `gpt-5.1` `2025-11-13` and `text-embedding-3-small` `1`, as `GlobalStandard`, with quota for two of each (one per environment): `az cognitiveservices usage list --location "$LOCATION" -o table`;
- Azure AI Search with the semantic ranker, and API Management's v2 tiers (Basic v2, Standard v2): both are listed by region on Azure's *Products available by region* page.

Models retire on dates Microsoft publishes in its model retirement schedule for Foundry; check it before you deploy.

---

## 5. Create the state storage

```bash
az group create --name rg-assistant-tfstate --location "$LOCATION"
az storage account create --name "$STATE_ACCOUNT" --resource-group rg-assistant-tfstate \
  --location "$LOCATION" --sku Standard_GZRS --kind StorageV2 \
  --allow-shared-key-access false --allow-blob-public-access false \
  --min-tls-version TLS1_2 --require-infrastructure-encryption true
az role assignment create --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --role "Storage Blob Data Contributor" \
  --scope "$(az storage account show -n "$STATE_ACCOUNT" -g rg-assistant-tfstate --query id -o tsv)"
az storage container create --name tfstate --account-name "$STATE_ACCOUNT" --auth-mode login
```

Shared keys are off: even an Owner needs the data role to write the state. If the last command is refused, wait a minute for the role to apply. The bootstrap adds the containers `tfstate-staging` and `tfstate-production`.

---

## 6. Apply the bootstrap

The bootstrap creates:

- four resource groups: `rg-assistant-tfstate` (adopted), `-shared`, `-staging`, `-production`;
- seven pipeline identities, each trusted from **one** GitHub environment, and two runtime identities;
- the registry `crassistant<suffix>`, shared by both environments;
- one Entra ID API application per environment, with the `Assistant.Ask` role;
- on the repository: the seven environments with their branch rules and reviewers, every variable both workflows read, and the `main` ruleset.

```bash
cat > infra/bootstrap/terraform.tfvars <<EOF
subscription_id       = "$SUBSCRIPTION_ID"
tenant_id             = "$TENANT_ID"
location              = "$LOCATION"
state_storage_account = "$STATE_ACCOUNT"
unique_suffix         = "$UNIQUE_SUFFIX"
github_repository     = $(gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')
production_reviewers  = { users = [$(gh api users/YOUR-LOGIN --jq .id)], teams = [] }
EOF
export GITHUB_TOKEN="$(gh auth token)"   # your token: admin of the repository
terraform -chdir=infra/bootstrap init -backend-config="storage_account_name=${STATE_ACCOUNT}"
terraform -chdir=infra/bootstrap apply
unset GITHUB_TOKEN
```

Replace `YOUR-LOGIN` with the reviewers' logins (several IDs, comma-separated), or use `teams`. Compare the file with [`terraform.tfvars.example`](./infra/bootstrap/terraform.tfvars.example); it is git-ignored. For a repository that has not opted in to immutable OIDC subjects, add `oidc_subject_format = "legacy"`.

**Check:**

```bash
gh variable list --repo "$REPO"
gh api "repos/$REPO/environments" --jq '.environments[].name'
```

The first lists thirteen repository variables, from `ACR_LOGIN_SERVER` to `TF_STATE_STORAGE`. The second lists `evaluation`, `evaluation-production`, `infra-plan`, `infra-production`, `infra-staging`, `production` and `staging`. Each environment has its own `AZURE_CLIENT_ID`. Nothing needs copying: the naming module gives the bootstrap the same names and addresses the environments will create. Role assignments can take a few minutes to apply.

---

## 7. First apply

```bash
gh api -X PUT "repos/$REPO/actions/permissions" -F enabled=true
gh workflow run terraform.yml --repo "$REPO" --ref main
```

In *Actions → terraform*, after the checks:

1. `staging` is planned, then that saved plan is applied in `infra-staging`.
2. `production` is planned; the run waits for a **production reviewer**, who reads the plan in the job summary and approves `infra-production`. The person who started the run cannot approve.

**Check:** `az resource list --resource-group rg-assistant-production --query '[].type' -o tsv | sort -u` lists API Management, Cognitive Services (Foundry), Search, Container Apps and the monitoring resources. The apps run a placeholder image until §8.

---

## 8. The first release

The ruleset on `main` now requires a pull request with `Lint & tests`, `Index (build and retrieval gate)`, `Evaluation gate` and `terraform-ok`. Start with a real change, your own README:

```bash
git switch -c readme
printf '# Assistant\n\nSee the pipeline and infrastructure READMEs in the portfolio.\n' > README.md
git add README.md && git commit -m "README"
git push -u origin readme
gh pr create --repo "$REPO" --fill
```

On the pull request:

- `Index (build and retrieval gate)`, in `evaluation`: builds a fresh index of `knowledge/` in staging's Search, and checks that the right passages come back.
- `Evaluation gate`, in `evaluation`: every question of `eval/dataset.jsonl` is answered through staging's gateway and scored by the judge.
- `terraform-ok`: `terraform.yml` checks the code and plans both environments read-only in `infra-plan`.

A reviewer approves, and you merge. In *Actions → llm-ci-cd*:

1. `Staging — candidate revision`: one image, built and pushed once, deployed with no traffic.
2. `Staging — evaluate the candidate`: the smoke test and the canary profile against that revision.
3. `Staging — promote`.
4. `Production — index (build and retrieval gate)`.
5. `Production — candidate revision (approval)`: waits for a production reviewer, then deploys the **same image** with no traffic, evaluated and promoted the same way.

**Check:**

```bash
URL="https://$(az containerapp show -g rg-assistant-production -n ca-assistant-production --query properties.configuration.ingress.fqdn -o tsv)"
curl -s "$URL/healthz"; echo
curl -s -o /dev/null -w '%{http_code}\n' "$URL/ask"
```

The first answers; the second prints `401`: only the environment's CI identity, and clients you add to `extra_api_clients`, may call the API ([infrastructure README §7](./README.md#7-operating-it)).

From tomorrow, `trace-eval` scores a sample (2 %) of yesterday's production answers every day at 06:17 UTC (coordinated universal time).

---

## 9. What the bootstrap sets, and what you set

| What | Who sets it |
|---|---|
| The seven environments, their branch rules and reviewers | The bootstrap |
| Thirteen repository variables, and the variables of each environment | The bootstrap |
| The `main` ruleset and its required checks (`required_checks`) | The bootstrap |
| `production_reviewers`, the subscription, the suffix | You, in `infra/bootstrap/terraform.tfvars`, applied by an administrator |
| Sizes, limits, contacts of each environment | You, in `infra/environments/*/main.tf`, through pull requests |

To change who reviews production, change `production_reviewers` and have an administrator apply the bootstrap again. No CI identity can.

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| An apply stops at **No example values left** | A `# EXAMPLE` comment remains in that environment's `main.tf` | §2.3, in a pull request |
| A sign-in fails with `AADSTS700213` (no matching federated identity record) | The job's environment is not the one its identity trusts, or the subject format differs | Compare the run with the bootstrap output `federated_subjects` |
| A deployment fails to create | No quota for that model, or the version is not offered in the region | §4. Request quota, then `gh workflow run terraform.yml --repo "$REPO" --ref main` |
| A call to a model returns 429 | The caller hit its token limit at the gateway | By design. Read the token metrics per caller in Application Insights; raise that environment's limit in a pull request if it is too low |
| `Index (build and retrieval gate)` fails | The right passages do not come back for the retrieval questions | Fix the documents or `index/config.yaml`. Changing the embedding model changes every vector: change `index/config.yaml` in the same pull request |
| `Evaluation gate` blocks | A score under its threshold | By design. The report names the rule and the rows |
| `Production — candidate revision` waits | It needs a production reviewer who did not start the run | Another reviewer approves |

---

## 11. Tear it down

1. Delete the environments and the shared resources:

   ```bash
   for g in production staging shared; do az group delete --name "rg-assistant-$g" --yes; done
   ```

2. Purge the soft-deleted services, so their names are free again:

   ```bash
   for env in staging production; do
     az cognitiveservices account purge --name "ais-assistant-$env-$UNIQUE_SUFFIX" \
       --resource-group "rg-assistant-$env" --location "$LOCATION"
     az apim deletedservice purge --service-name "apim-assistant-$env-$UNIQUE_SUFFIX" --location "$LOCATION"
   done
   ```

3. Delete the two API applications in Entra ID, then the state with its locks:

   ```bash
   for v in API_CLIENT_ID_STAGING API_CLIENT_ID_PRODUCTION; do
     az ad app delete --id "$(gh variable get "$v" --repo "$REPO")"
   done
   az lock delete --ids $(az lock list --resource-group rg-assistant-tfstate --query '[].id' -o tsv)
   az group delete --name rg-assistant-tfstate --yes
   ```

---

## Appendix: every variable and secret

**Repository variables**, all written by the bootstrap:

| Name | Value | Read by |
|---|---|---|
| `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` | Your tenant and subscription | Every sign-in; `ARM_*`, `TF_VAR_*` in `_root.yml` |
| `AZURE_LOCATION` | Your region | For reference |
| `AZURE_NAME`, `AZURE_UNIQUE_SUFFIX` | `assistant`, your suffix | `TF_VAR_name`, `TF_VAR_unique_suffix` |
| `TF_STATE_STORAGE` | Your state account | `terraform init` |
| `API_CLIENT_ID_STAGING`, `API_CLIENT_ID_PRODUCTION` | Each environment's API application | `TF_VAR_api_client_id` of that environment |
| `ACR_LOGIN_SERVER` | `crassistant<suffix>.azurecr.io` | The release |
| `CHAT_DEPLOYMENT`, `EMBEDDING_DEPLOYMENT`, `JUDGE_DEPLOYMENT`, `JUDGE_IS_REASONING_MODEL` | `chat`, `embedding`, `judge`, `true` | Indexing and evaluations |

**Environment variables**, all written by the bootstrap:

| Name | In | Value | Read by |
|---|---|---|---|
| `AZURE_CLIENT_ID` | All seven environments | The one identity that environment unlocks | Every job's sign-in |
| `RESOURCE_GROUP`, `CONTAINER_APP_NAME`, `GATEWAY_URL`, `SEARCH_ENDPOINT`, `AZURE_AI_PROJECT_ENDPOINT`, `API_SCOPE`, `RUNTIME_CLIENT_ID`, `TRACE_SAMPLE_RATE`, `LOG_ANALYTICS_WORKSPACE_NAME` | Every environment with a target: `infra-staging`, `evaluation` and `staging` (staging's values); `infra-production`, `evaluation-production` and `production` (production's). Not `infra-plan` | That environment's resources | `llm-ci-cd.yml`, `trace-eval.yml` |

**Terraform inputs.** The bootstrap's are in your local `terraform.tfvars` (§6). The environments' `subscription_id`, `tenant_id`, `name`, `unique_suffix` and `api_client_id` come from the variables above, as `TF_VAR_*`.

**Secrets: none.** Every sign-in is OIDC with a federated credential; every service authenticates with Entra ID.
