# Tutorial · LLMOps · Enterprise: a private RAG assistant across three Azure subscriptions, with private runners and a model-risk gate

**What you will have at the end.** One GitHub repository, in an organisation, holding:

- a retrieval-augmented (RAG) assistant: its code, prompt, documents, evaluation set, frozen holdout set and red-team objectives;
- its Terraform code: a bootstrap, two modules for each environment's landing zone and services, two environments, and a Conftest policy;
- six workflows: `llm-ci-cd`, `model-upgrade`, `redteam`, `trace-eval`, `terraform` and `_root`.

From it, in three Azure subscriptions:

- **shared:** the Terraform state, every identity, one private registry;
- **staging** and **production:** each a landing zone (private network, private DNS zones, Deny policies, the runners' network) and the same services: Azure AI Search, Foundry with pinned deployments, Content Safety, API Management as the only route to the models, and the assistant on an internal Container Apps environment.

Nothing in staging or production answers on the internet; Azure Policy refuses public services in both subscriptions. The pipeline's jobs that reach those services run on **GitHub-hosted runners placed in your network**.

How a change reaches production:

- A pull request indexes the documents in staging, checks retrieval, scores the answers, and checks the frozen holdout set.
- A merge releases to staging with no traffic, evaluates and red-teams the candidate, promotes it, writes a risk report, and waits for the **model-risk** reviewers. Production then builds its index and releases the same image, behind a **production** reviewer, twice: before the candidate and before the promotion.
- A merge that changes `infra/` applies staging, then production after a reviewer reads its plan. Conftest checks every plan first.

No key, password, client secret or GitHub App key exists anywhere.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/llmops/enterprise/README.md) and the [infrastructure README](./README.md) explain every control and why it exists. This page gives the order to do things in, the command that produces every value, and how to check each step.

**Time and cost.** A day, spread over several people. Both environments run API Management Standard v2, Azure AI Search, private endpoints and a NAT gateway all the time; the models are billed by the token, within the limits the gateway enforces. Estimate it in the [Azure pricing calculator](https://azure.microsoft.com/pricing/calculator/). Each environment has a budget alert (§2.4). Section 11 removes everything.

**Who does what.**

| Role | Needed for | Rights |
|---|---|---|
| Azure administrator | §4–§6, §11 | **Owner** of the three subscriptions (or User Access Administrator plus Contributor), and an Entra ID role that can register applications, such as **Application Developer** |
| GitHub organisation owner | §2.1, §7 | Creates teams; creates the hosted network configurations and runner groups. The organisation's plan must offer Azure private networking for GitHub-hosted runners |
| GitHub repository administrator | §2, §6 | **Admin** on the repository: the bootstrap writes its settings with this person's token |
| Production reviewers (`release-managers`) | §8 onward | Approve `infra-production` and `production`; cannot approve a run they started |
| Model-risk reviewers (`model-risk`) | §9 onward | Approve `model-risk`; code owners of the prompt, the thresholds, the datasets and the gates |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `az`, `gh`, `terraform`, `uv`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| LLM (large language model), LLMOps (large-language-model operations) | The model that writes the answers; the practices that test, ship and watch an LLM feature as reliably as ordinary code. |
| AI (artificial intelligence), Azure AI Search | Azure's search service; here it holds the document indexes. |
| RAG (retrieval-augmented generation), index, embedding | The assistant searches its documents, then answers from what it found. The index is the searchable copy; an embedding is a passage's meaning as numbers. |
| Microsoft Foundry, deployment, judge, Content Safety | Azure's service for models; one pinned model under a name; a separate model that scores answers; Azure's service that screens messages for attacks and harm. |
| API (application programming interface), API Management | The assistant's web interface; Azure's gateway, the only route to the models. |
| Holdout set, red team | Questions the assistant is never tuned on, frozen and checked by hash; automated attacks that try to make the assistant misbehave. |
| Entra ID, tenant, subscription | Microsoft's identity service; your organisation's directory; an Azure billing and access boundary. Here, three. |
| Landing zone, DNS (domain name system), NAT (network address translation) | An environment's network and guardrails; private DNS zones make the services' names resolve to private addresses inside the network; the NAT gateway gives the runners one fixed way out. |
| Azure Policy, Deny | Rules Azure enforces on every request in a subscription; a Deny rule refuses a public service whoever asks. |
| GitHub-hosted runner with Azure private networking, runner group | A machine GitHub runs for a job, whose network interface GitHub places in your subnet. A runner group is the named set of such runners a workflow asks for. |
| Managed identity, client ID | An Azure identity for a program, with no password; the ID that names it. |
| OIDC (OpenID Connect), federated credential | GitHub gives each run a short-lived OIDC token naming its repository and environment; a federated credential lets Entra ID accept that exact token. |
| ACR (Azure Container Registry), Container Apps, revision | Azure's image registry; its container service; one deployed version of the app. |
| Repository variable, environment, ruleset | `vars.NAME`; a named gate with its own rules, variables and reviewers; the rules on `main`. |
| Terraform state, root, bootstrap, Conftest | Terraform's record of what it manages; a folder applied as one unit; the root an administrator applies by hand; the tool that checks every plan against `policy/`. |
| JSON (JavaScript object notation) | The format of `gh api` and `terraform output -json`. |

---

## 1. Before you start

**GitHub plan: GitHub Enterprise Cloud.** The repository is **private** (§2) and uses required reviewers on the production and model-risk environments, code owners and rulesets. In a private repository, required reviewers are offered only by GitHub Enterprise Cloud. A GitHub Free or Team organisation can follow this tutorial only with a public repository. A public repository shows the code to anyone; nothing secret is stored in it, because every workflow signs in through OIDC. The organisation's plan must also offer Azure private networking for GitHub-hosted runners (§7). See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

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

**2.1 Teams.** The code owners file and the gates name teams. Create them, each with **write** access to the repository once it exists (§2.2):

```bash
ORG=my-org
for t in assistant-engineers model-risk platform release-managers; do
  gh api -X POST "orgs/$ORG/teams" -f name="$t" -f privacy=closed
done
```

Add people to each. `release-managers` approves production; `model-risk` approves each model release and owns what the assistant is judged on.

**2.2 The repository, with Actions turned off:**

```bash
gh repo create "$ORG/assistant" --private --clone
gh api -X PUT "repos/$ORG/assistant/actions/permissions" -F enabled=false
for t in assistant-engineers model-risk platform release-managers; do
  gh api -X PUT "orgs/$ORG/teams/$t/repos/$ORG/assistant" -f permission=push
done
cd assistant && git branch -M main
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
P=../portfolio/catalog
cp -R "$P/pipelines/llmops/enterprise/." .
rm catalog.yaml README.md        # the portfolio's page; write your own README
cp "$P"/infrastructure/llmops/enterprise/.github/workflows/*.yml .github/workflows/
cp -R "$P/infrastructure/llmops/enterprise/infra" "$P/infrastructure/llmops/enterprise/policy" .
printf '%s\n' .venv/ reports/ .pytest_cache/ .ruff_cache/ __pycache__/ > .gitignore
uv sync --locked && uv run --locked ruff check . && uv run --locked pytest
```

**2.3 Code owners.** In `.github/CODEOWNERS`, replace `@ledgerly/` with `@my-org/` (and the team names, if yours differ), and delete the `EXAMPLE` comment line:

```bash
sed -i.bak "s/@ledgerly\//@${ORG}\//g" .github/CODEOWNERS && rm .github/CODEOWNERS.bak
```

**2.4 Example values, and the gateway's first apply.** Eight lines end in `# EXAMPLE` in `infra/environments/staging/main.tf` and `production/main.tf`; each environment's apply refuses to start while one is left:

| Value | What to put |
|---|---|
| `gateway.publisher_name`, `gateway.publisher_email` | Your organisation's name, and a team address: Azure sends API Management notices there |
| `budget.start_date` | The first day of a month, this month or later, as `2027-01-01T00:00:00Z` |
| `budget.contact_emails` | Who receives the budget alert |

Delete each `# EXAMPLE` comment. In the same two files, set `public_network_access = true` in the `gateway` block. Azure refuses to create an API Management Standard v2 instance with its public endpoint already disabled; it accepts disabling it only once the private endpoint exists. You set it back to `false` in §9, the next change ([infrastructure README §6.4](./README.md#64-a-new-environments-first-apply-the-gateway-in-two-steps)).

**2.5 Push it**, before the bootstrap turns on the `main` ruleset:

```bash
git add -A
git commit -m "Assistant, pipeline, infrastructure and policy"
git push -u origin main
```

---

## 3. Collect your values

```bash
cat > ~/llmops-enterprise.env <<'EOF'
export ORG="my-org"
export TENANT_ID="00000000-0000-0000-0000-000000000000"
export SHARED_SUB="00000000-0000-0000-0000-000000000001"
export STAGING_SUB="00000000-0000-0000-0000-000000000002"
export PRODUCTION_SUB="00000000-0000-0000-0000-000000000003"
export LOCATION="swedencentral"
export STATE_ACCOUNT="acmeassistanttfstate"  # 3–24 lowercase letters and digits, globally unique
export UNIQUE_SUFFIX="k3x9"                  # 4–8 lowercase letters and digits
export REPO="$ORG/assistant"
EOF
source ~/llmops-enterprise.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| `TENANT_ID` | Your directory | `az account show --query tenantId -o tsv` | Bootstrap input `tenant_id`; variable `AZURE_TENANT_ID` |
| Three subscription IDs | Shared, staging, production; all different | `az account list --query '[].{name: name, id: id}' -o table` | Bootstrap input `subscription_ids`; variables `SHARED_SUBSCRIPTION_ID`, `STAGING_SUBSCRIPTION_ID`, `PRODUCTION_SUBSCRIPTION_ID` |
| `LOCATION` | One region | §4 | Bootstrap input `location`; variable `AZURE_LOCATION` |
| `STATE_ACCOUNT` | Terraform's state, in the shared subscription | `az storage account check-name --name "$STATE_ACCOUNT"` | Bootstrap input `state_storage_account`; variable `TF_STATE_STORAGE` |
| `UNIQUE_SUFFIX` | With `name` (`assistant`), every resource name and address | You choose it | Bootstrap input `unique_suffix`; variable `AZURE_UNIQUE_SUFFIX` |
| Repository numeric IDs | What the federated credentials trust | `gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | Bootstrap input `github_repository` |
| Organisation's database ID | What GitHub's network settings in Azure name | `gh api graphql -f query="{ organization(login: \"$ORG\") { databaseId } }" --jq .data.organization.databaseId` | Bootstrap input `github_business_id` |
| Team IDs | The two reviewer groups | `gh api "orgs/$ORG/teams/release-managers" --jq .id`, and `model-risk` | Bootstrap inputs `production_reviewers`, `model_risk_reviewers` |

**Secrets: none.** Every other variable is written by the bootstrap.

---

## 4. Sign in, and check the region

```bash
az login --tenant "$TENANT_ID"
for s in "$SHARED_SUB" "$STAGING_SUB" "$PRODUCTION_SUB"; do az account show --subscription "$s" --query name -o tsv; done
az cognitiveservices model list --location "$LOCATION" \
  --query "[?model.name=='gpt-5-mini' || model.name=='gpt-5.1' || model.name=='text-embedding-3-small'].{name:model.name, version:model.version}" -o table
```

The region must offer, with quota in **both** the staging and the production subscription:

- `gpt-5-mini` `2025-08-07`, `gpt-5.1` `2025-11-13` and `text-embedding-3-small` `1`, as `GlobalStandard`: `az cognitiveservices usage list --location "$LOCATION" --subscription "$STAGING_SUB" -o table`, and the same for production;
- Content Safety with Prompt Shields, Azure AI Search with the semantic ranker, and API Management Standard v2: listed by region on Azure's *Products available by region* page.

Models retire on dates Microsoft publishes in its model retirement schedule for Foundry; check it before you deploy.

---

## 5. Create the state storage, in the shared subscription

```bash
az account set --subscription "$SHARED_SUB"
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

If the last command is refused, wait a minute for the role to apply.

---

## 6. Apply the bootstrap

The bootstrap works in all three subscriptions. It creates:

- in **shared**: the state containers, seven pipeline identities (each trusted from one GitHub environment) and two runtime identities, the registry (Premium, public access off), one Entra ID API application per environment;
- in **staging** and **production**: the landing zone (two resource groups, the network and its four subnets, private DNS zones, the registry's private endpoint, the runners' NAT gateway and GitHub's network settings, three Deny policies, the Terraform identities' roles);
- on the repository: eight environments with their branch rules and reviewers, every variable the workflows read, and the `main` ruleset with code owner review.

```bash
cat > infra/bootstrap/terraform.tfvars <<EOF
subscription_ids = { shared = "$SHARED_SUB", staging = "$STAGING_SUB", production = "$PRODUCTION_SUB" }
tenant_id             = "$TENANT_ID"
location              = "$LOCATION"
state_storage_account = "$STATE_ACCOUNT"
unique_suffix         = "$UNIQUE_SUFFIX"
github_repository     = $(gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')
github_business_id    = "$(gh api graphql -f query="{ organization(login: \"$ORG\") { databaseId } }" --jq .data.organization.databaseId)"
production_reviewers  = { users = [], teams = [$(gh api "orgs/$ORG/teams/release-managers" --jq .id)] }
model_risk_reviewers  = { users = [], teams = [$(gh api "orgs/$ORG/teams/model-risk" --jq .id)] }
EOF
export GITHUB_TOKEN="$(gh auth token)"   # your token: admin of the repository
terraform -chdir=infra/bootstrap init -backend-config="storage_account_name=${STATE_ACCOUNT}"
terraform -chdir=infra/bootstrap apply
unset GITHUB_TOKEN
```

Compare the file with [`terraform.tfvars.example`](./infra/bootstrap/terraform.tfvars.example); it is git-ignored. Role and policy assignments can take a few minutes to take effect.

**Check:**

```bash
gh api "repos/$REPO/environments" --jq '.environments[].name'
terraform -chdir=infra/bootstrap output -json runner_egress_ips
```

The first lists `evaluation`, `evaluation-production`, `infra-plan`, `infra-production`, `infra-staging`, `model-risk`, `production` and `staging`. The second prints each environment's one public outbound address, to add to allow lists (GitHub's IP allow list, firewalls) if you use them.

---

## 7. GitHub's side of the runners (an organisation owner)

The GitHub provider cannot create a hosted network configuration or a hosted runner group, so this is done in GitHub's settings. For each environment:

1. Read the ID GitHub asks for:

   ```bash
   terraform -chdir=infra/bootstrap output -json runner_network_settings_ids
   ```

2. *Organisation settings → Hosted compute networking → New network configuration → Azure private network*: paste that environment's ID.
3. *Organisation settings → Actions → Runner groups → New runner group*: `llmops-staging` (or `llmops-production`), with GitHub-hosted runners on that network configuration. Make it available to this repository only, and limit `llmops-production` to the workflows `llm-ci-cd.yml` and `trace-eval.yml`.

**Check:** each network configuration shows as ready on the same page, and each runner group lists its runner. The names are fixed: the pipeline's workflows ask for `llmops-staging` and `llmops-production`.

---

## 8. First apply

```bash
gh api -X PUT "repos/$REPO/actions/permissions" -F enabled=true
gh workflow run terraform.yml --repo "$REPO" --ref main
```

In *Actions → terraform*, after the checks: `staging` is planned, Conftest checks the plan (it **warns** about the gateway's public access, as expected for a first apply), and that saved plan is applied in `infra-staging`. Then `production` is planned and checked, and waits for a **production reviewer** who did not start the run. The Terraform jobs run on GitHub's standard runners: they talk only to Azure Resource Manager and the state account, so a broken runner network can never block the change that repairs it.

**Check:**

```bash
az resource list --subscription "$PRODUCTION_SUB" --resource-group rg-assistant-production --query '[].type' -o tsv | sort -u
```

It lists API Management, Cognitive Services (Foundry and Content Safety), Search, Container Apps and the monitoring resources.

---

## 9. Close the gateway, and release the first model

**9.1 The pull request.** It is both the gateway's second step and the first change through the full gates:

```bash
git switch -c close-gateway
sed -i.bak 's/public_network_access = true/public_network_access = false/' infra/environments/*/main.tf
rm infra/environments/*/main.tf.bak
git commit -am "Gateway: public endpoint off, now that the private endpoint exists"
git push -u origin close-gateway
gh pr create --repo "$REPO" --fill
```

The required checks run, the pipeline's on the `llmops-staging` runners inside staging's network:

- `Lint & tests`;
- `Index (build and retrieval gate)`: a fresh index of the documents in staging's Search, and the retrieval check;
- `Evaluation gate`: every question answered through staging's gateway, scored by the judge;
- `terraform-ok`: both environments planned in `infra-plan` and checked by Conftest.

`Holdout gate` also runs. A code owner of `.github/` and `infra/` approves, and you merge.

**9.2 The infrastructure.** `terraform` applies staging, then production after a reviewer. **Check** that both gateways are private now:

```bash
for env in staging production; do
  terraform -chdir=infra/environments/$env init -backend-config="storage_account_name=${STATE_ACCOUNT}" >/dev/null
  terraform -chdir=infra/environments/$env output gateway_public_network_access
done
```

Both print `false`. Reading the state needs your Storage Blob Data role (§5).

**9.3 The release.** In *Actions → llm-ci-cd*:

1. `Staging — candidate revision`, `Staging — evaluate the candidate`, `Staging — red team the candidate`, `Staging — promote`.
2. `Risk report`, then `Model-risk approval`: waits for the model-risk team, who read the report.
3. `Production — index (build and retrieval gate)`.
4. `Production — candidate revision (approval)`: waits for a production reviewer, then deploys the **same image** with no traffic.
5. `Production — evaluate the candidate`, then `Production — promote (approval)`, again behind a production reviewer.

**Check.** The assistant has no public address, so you check it through the jobs that run inside the network. `Staging — evaluate the candidate` and `Production — evaluate the candidate` smoke-test the new revision (health, sign-in required, a sourced answer), and each writes its gate's result to the run's summary and its scores to an artifact. The risk report is in the summary too. *Deployments*, on the repository's main page, lists `staging` and `production` with this commit.

**From now on:**

- `redteam` runs every Monday at 04:41 UTC (coordinated universal time) against staging; `trace-eval` scores a sample of yesterday's production answers every day at 06:17 UTC.
- To try a new chat model version, set `chat_candidate` in staging's `main.tf`, merge, then run `model-upgrade` ([infrastructure README §7](./README.md#7-operating-it)).

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| An apply stops at **No example values left** | A `# EXAMPLE` comment remains in that environment's `main.tf` | §2.4, in a pull request |
| The first apply cannot create API Management | `public_network_access` was `false` for a new environment | §2.4: `true` for the first apply, `false` in the next change |
| A plan fails at **Conftest** | The plan breaks a rule of `policy/`: a public endpoint, a key, an unpinned model | The message names the rule and the resource. Fix the code |
| An apply is refused with a policy error | The request broke a Deny assignment in that subscription | Conftest should have caught it: fix the code, never the policy |
| A pipeline job waits forever for a runner | The runner group is missing, not open to this repository or workflow, or its network configuration is not ready | §7; check that `snet-runners` still has its security group and NAT gateway |
| A sign-in fails with `AADSTS700213` (no matching federated identity record) | The job's environment is not the one its identity trusts | Compare with the bootstrap output `federated_subjects` |
| Answers refused with `GatewayContentSafety`, or 503 `content_safety_unavailable` | An attack or harm score over the threshold; or Content Safety did not answer within 10 seconds | The gateway's logs. Thresholds change only through model risk; for 503, check Content Safety's private endpoint and the gateway identity's role |
| A model call returns 429 | The caller hit its token limit | By design; raise that environment's `token_limits` in a pull request if it is too low |
| `Model-risk approval` or a production job waits | It needs a reviewer from that group who did not start the run | Another reviewer approves |

---

## 11. Tear it down

1. In the staging and production subscriptions, delete the resource groups, then the Deny policy assignments (they are on the subscription, not in a group) and purge the soft-deleted services:

   ```bash
   for env in staging production; do
     sub=$([ "$env" = staging ] && echo "$STAGING_SUB" || echo "$PRODUCTION_SUB")
     az group delete --subscription "$sub" --name "rg-assistant-$env" --yes
     az group delete --subscription "$sub" --name "rg-assistant-$env-network" --yes
     for a in $(az policy assignment list --subscription "$sub" --query "[?starts_with(name, 'assistant-')].name" -o tsv); do
       az policy assignment delete --subscription "$sub" --name "$a"
     done
     for kind in ais cs; do
       az cognitiveservices account purge --subscription "$sub" --name "$kind-assistant-$env-$UNIQUE_SUFFIX" \
         --resource-group "rg-assistant-$env" --location "$LOCATION"
     done
     az apim deletedservice purge --subscription "$sub" --service-name "apim-assistant-$env-$UNIQUE_SUFFIX" --location "$LOCATION"
   done
   ```

2. In the shared subscription, delete the two API applications, the shared group, then the state with its locks:

   ```bash
   for v in API_CLIENT_ID_STAGING API_CLIENT_ID_PRODUCTION; do
     az ad app delete --id "$(gh variable get "$v" --repo "$REPO")"
   done
   az group delete --subscription "$SHARED_SUB" --name rg-assistant-shared --yes
   az lock delete --ids $(az lock list --subscription "$SHARED_SUB" --resource-group rg-assistant-tfstate --query '[].id' -o tsv)
   az group delete --subscription "$SHARED_SUB" --name rg-assistant-tfstate --yes
   ```

3. In GitHub, delete the two runner groups and the two network configurations (§7).

---

## Appendix: every variable and secret

**Repository variables**, all written by the bootstrap:

| Name | Value | Read by |
|---|---|---|
| `AZURE_TENANT_ID` | Your tenant | Every sign-in |
| `SHARED_SUBSCRIPTION_ID`, `STAGING_SUBSCRIPTION_ID`, `PRODUCTION_SUBSCRIPTION_ID` | The three subscriptions | `_root.yml` (`ARM_*`, `TF_VAR_*`); `SHARED_SUBSCRIPTION_ID` also the release (the registry) |
| `AZURE_LOCATION` | Your region | For reference |
| `AZURE_NAME`, `AZURE_UNIQUE_SUFFIX` | `assistant`, your suffix | `TF_VAR_name`, `TF_VAR_unique_suffix` |
| `TF_STATE_STORAGE` | Your state account | `terraform init` |
| `API_CLIENT_ID_STAGING`, `API_CLIENT_ID_PRODUCTION` | Each environment's API application | `TF_VAR_api_client_id` of that environment |
| `ACR_LOGIN_SERVER` | The private registry | The release |
| `CHAT_DEPLOYMENT`, `EMBEDDING_DEPLOYMENT`, `JUDGE_DEPLOYMENT`, `JUDGE_IS_REASONING_MODEL` | `chat`, `embedding`, `judge`, `true` | Indexing, evaluations, red team, model upgrade |

**Environment variables**, all written by the bootstrap:

| Name | In | Read by |
|---|---|---|
| `AZURE_CLIENT_ID` | The seven environments that unlock an identity (all but `model-risk`) | Every job's sign-in |
| `AZURE_SUBSCRIPTION_ID`, `RESOURCE_GROUP`, `CONTAINER_APP_NAME`, `GATEWAY_URL`, `SEARCH_ENDPOINT`, `AZURE_AI_PROJECT_ENDPOINT`, `API_SCOPE`, `RUNTIME_CLIENT_ID`, `TRACE_SAMPLE_RATE`, `LOG_ANALYTICS_WORKSPACE_NAME` | `infra-staging`, `evaluation`, `staging` (staging's values); `infra-production`, `evaluation-production`, `production` (production's) | `llm-ci-cd.yml`, `model-upgrade.yml`, `redteam.yml`, `trace-eval.yml` |

**Terraform inputs.** The bootstrap's are in your local `terraform.tfvars` (§6). The environments' `subscription_id`, `shared_subscription_id`, `tenant_id`, `name`, `unique_suffix` and `api_client_id` come from the variables above, as `TF_VAR_*`.

**Secrets: none.** Every sign-in is OIDC with a federated credential; every service authenticates with Entra ID.
