# Tutorial · LLMOps · Startup: from an empty repository to an evaluated LLM assistant on Azure, with no stored key

**What you will have at the end.** One GitHub repository holding:

- a small support assistant that answers questions from one handbook, using a model on Microsoft Foundry;
- its prompt, its evaluation questions and its thresholds;
- its Terraform code;
- two workflows.

Every pull request:

- runs the tests;
- asks the assistant every evaluation question, has a **separate judge model** score the answers, and blocks the merge if a score falls under its threshold.

Every merge to `main`:

- builds one image and deploys it as a revision with no traffic;
- evaluates that deployed revision again;
- then, through the `production` environment, sends it the traffic.

The assistant's address refuses any caller without an Entra ID token issued for it. No API key, password or client secret exists anywhere: GitHub signs in to Azure with short-lived tokens, and the app reaches the models with its own managed identity.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/llmops/startup/README.md) and the [infrastructure README](./README.md) explain the gate, the judge, the identities and why each exists. This page gives the order to do things in, the command that gives every value, and how to check each step.

**Time and cost.** About an hour and a half the first time. The models are billed by the token. Each evaluation run asks every question of the dataset and has the judge score each answer, so it costs a little on every pull request and every release ([what a run costs](../../../pipelines/llmops/startup/README.md#33-what-a-run-costs)). Container Apps scales to zero; the registry and the logs cost little at this size. The budget you set in §3 sends an alert before the spending surprises you. Section 11 removes everything.

**Who does what.** One person can do all of it, with these rights:

| Role | Needed for | Rights |
|---|---|---|
| Azure administrator | §4–§6, §11 | **Owner** of the subscription (or User Access Administrator plus Contributor), and an Entra ID role that can register applications, such as **Application Developer** |
| GitHub repository administrator | §2, §7, §9 | **Admin** on the repository |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `az`, `gh`, `terraform`, `uv`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| LLM (large language model), LLMOps (large-language-model operations) | The model that writes the answers; the practices that test, ship and watch an LLM feature as reliably as ordinary code. |
| Microsoft Foundry, deployment | Azure's service for models. A deployment is one model at one pinned version, under a name the code calls. |
| Judge | A second, separate model deployment that scores the assistant's answers. Kept separate so that changing the assistant's model does not change the grading. |
| Entra ID, tenant, subscription | Microsoft's identity service; your organisation's directory in it; the Azure billing and access boundary the resources live in. |
| Managed identity, client ID | An Azure identity for a program, with no password. The client ID names it. |
| App registration, app role | The assistant's API, registered in Entra ID. Callers need its `Assistant.Ask` role and a token issued for it. |
| OIDC (OpenID Connect), federated credential | GitHub gives each run a short-lived OIDC token naming its repository, branch and environment. A federated credential on a managed identity lets Entra ID accept that exact token instead of a secret. |
| API (application programming interface) | The assistant's web interface: `POST /ask`, `GET /healthz`. |
| ACR (Azure Container Registry), Container Apps, revision | Azure's image registry; its service that runs containers; one deployed version of the app, which can receive part or none of the traffic. |
| Repository variable, environment | Non-secret settings read as `vars.NAME`; a named gate (here `infrastructure`, `production`) with its own rules. |
| Terraform state, bootstrap | Terraform's record of what it manages, kept in an Azure Storage account; the part an administrator applies once by hand. |
| HCL (HashiCorp configuration language), JSON (JavaScript object notation) | Terraform's language, in which `TF_BUDGET` is written; the format of `terraform output -json`. |

---

## 1. Before you start

**Accounts.** A GitHub account; an Azure subscription in an Entra ID tenant.

**GitHub plan.** §2 creates a **private** repository. In a private repository, the environments and their `main`-only rule (§7.2), and the ruleset that protects `main` (§9), need GitHub Pro, Team or Enterprise: GitHub Free offers them in public repositories only. **Required reviewers** on an environment, an option this tutorial mentions, need a public repository unless you have GitHub Enterprise Cloud. On GitHub Free, create the repository with `--public` instead of `--private`: anyone can then read the code, but nothing secret is stored in it, because the workflows sign in to Azure through OIDC. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| Azure CLI (`az`) | 2.80 or later | [github.com/Azure/azure-cli](https://github.com/Azure/azure-cli) | `az version` |
| Terraform | 1.17.x (the workflow pins 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `uv` | 0.13 | [docs.astral.sh/uv](https://docs.astral.sh/uv/getting-started/installation/) | `uv --version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |

---

## 2. Create the repository and put the code in it

```bash
gh auth login
gh repo create my-org/assistant --private --clone
cd assistant && git branch -M main
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
P=../portfolio/catalog
cp -R "$P/pipelines/llmops/startup/." .
rm catalog.yaml README.md        # the portfolio's page; write your own README
cp "$P/infrastructure/llmops/startup/.github/workflows/terraform.yml" .github/workflows/
cp -R "$P/infrastructure/llmops/startup/infra" .
printf '%s\n' .venv/ reports/ .pytest_cache/ .ruff_cache/ __pycache__/ > .gitignore
```

The `infra/` folder brings its own `.gitignore` for Terraform's files. The root one keeps the virtual environment and local reports out of Git.

Run the checks that need no Azure access, as `Lint & tests` does:

```bash
uv sync --locked
uv run --locked ruff check . && uv run --locked ruff format --check . && uv run --locked pytest
```

The evaluation itself calls the models, so it runs in CI once Azure exists. **Do not push yet**: the workflows need the variables of §7.

---

## 3. Collect your values

```bash
cat > ~/llmops-startup.env <<'EOF'
export TENANT_ID="00000000-0000-0000-0000-000000000000"        # az account show --query tenantId -o tsv
export SUBSCRIPTION_ID="00000000-0000-0000-0000-000000000000"  # az account show --query id -o tsv
export LOCATION="swedencentral"            # a region with both models (§4)
export STATE_ACCOUNT="acmeassistanttfstate" # 3–24 lowercase letters and digits, globally unique
export UNIQUE_SUFFIX="x7k2"                 # 4–8 lowercase letters and digits
export REPO="my-org/assistant"
EOF
source ~/llmops-startup.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| `TENANT_ID`, `SUBSCRIPTION_ID` | Your directory and your subscription | `az account show --query '{tenant: tenantId, subscription: id}'` | Bootstrap inputs; variables `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` |
| `LOCATION` | Where everything lives | §4's model check | Bootstrap input `location`; variable `AZURE_LOCATION` |
| `STATE_ACCOUNT` | The storage account for Terraform's state | You choose it: `az storage account check-name --name "$STATE_ACCOUNT"` says if it is free | Bootstrap input `state_storage_account`; variable `TF_STATE_STORAGE` |
| `UNIQUE_SUFFIX` | Makes the Foundry subdomain and the registry name globally unique | You choose it | Variable `AZURE_UNIQUE_SUFFIX` |
| The budget | A monthly amount in your billing currency, a start date, and who gets the alert | You choose them. The start date must be the first day of a month. Use a team address: repository variables are visible to everyone who can read the repository | Variable `TF_BUDGET`, as HCL: `{amount=150,start_date="2027-01-01T00:00:00Z",contact_emails=["ops@example.com"]}` |
| Repository numeric IDs | What the federated credentials trust | `gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | Bootstrap input `github_repository` |

**Secrets: none.**

---

## 4. Sign in, and check the models

```bash
az login --tenant "$TENANT_ID"
az account set --subscription "$SUBSCRIPTION_ID"
az account show --query '{name: name, id: id, tenant: tenantId}' -o table
```

The stack deploys two models, as `GlobalStandard` deployments:

- `gpt-5-mini`, version `2025-08-07`, for the assistant;
- `gpt-5.1`, version `2025-11-13`, for the judge.

Check that your region offers both:

```bash
az cognitiveservices model list --location "$LOCATION" \
  --query "[?model.name=='gpt-5-mini' || model.name=='gpt-5.1'].{name:model.name, version:model.version, skus:model.skus[].name}" -o table
```

Each must list version and `GlobalStandard`. Then check your quota for them in the Foundry portal (*Quota*) or with `az cognitiveservices usage list --location "$LOCATION" -o table`; each deployment asks for 50 (thousand tokens per minute). Models retire on dates Microsoft publishes in its model retirement schedule for Foundry. When this was written, it listed `gpt-5-mini` `2025-08-07` as generally available until 2027-07-13. Check the schedule before you deploy, and change `models` in `infra/` if a version is near its date.

---

## 5. Create the state storage

The resource group name is `rg-<name>-tfstate`, and `name` is `assistant` unless you change it in the bootstrap's inputs:

```bash
az group create --name rg-assistant-tfstate --location "$LOCATION"
az storage account create --name "$STATE_ACCOUNT" --resource-group rg-assistant-tfstate \
  --location "$LOCATION" --sku Standard_GZRS --kind StorageV2 \
  --allow-shared-key-access false --allow-blob-public-access false \
  --min-tls-version TLS1_2 --require-infrastructure-encryption true
```

Shared keys are off: the state is reachable only with Entra ID, so even an Owner needs a data role to write it:

```bash
az role assignment create --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --role "Storage Blob Data Contributor" \
  --scope "$(az storage account show -n "$STATE_ACCOUNT" -g rg-assistant-tfstate --query id -o tsv)"
az storage container create --name tfstate --account-name "$STATE_ACCOUNT" --auth-mode login
```

If the last command is refused, wait a minute: a new role assignment takes a moment to apply. **Check:** `az storage container exists --name tfstate --account-name "$STATE_ACCOUNT" --auth-mode login` prints `"exists": true`.

---

## 6. Apply the bootstrap

The bootstrap creates:

- the app's resource group `rg-assistant`, and adopts the state's;
- four managed identities, each trusted from exact GitHub contexts only: `tf-plan` (pull requests), `tf-apply` (the `infrastructure` environment), `eval` (pull requests and `main`), `deploy` (`main` and the `production` environment);
- the assistant's API in Entra ID, with the `Assistant.Ask` role given to `eval`;
- locks that stop anyone deleting the state by mistake, and audit logs of who reads it.

```bash
cat > infra/bootstrap/terraform.tfvars <<EOF
subscription_id       = "$SUBSCRIPTION_ID"
tenant_id             = "$TENANT_ID"
location              = "$LOCATION"
state_storage_account = "$STATE_ACCOUNT"
github_repository     = $(gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')
EOF
terraform -chdir=infra/bootstrap init -backend-config="storage_account_name=${STATE_ACCOUNT}"
terraform -chdir=infra/bootstrap apply
```

Compare the file with [`terraform.tfvars.example`](./infra/bootstrap/terraform.tfvars.example); `terraform.tfvars` is git-ignored. The repository line is a JSON object, which Terraform's language accepts. New repositories carry immutable OIDC subjects, the default here; for an older repository that has not opted in, add `oidc_subject_format = "legacy"`.

**Check:** `terraform -chdir=infra/bootstrap output -json github_variables` prints twelve values, among them four client IDs and `API_SCOPE`. Role assignments can take a few minutes to take effect.

---

## 7. Configure GitHub

**7.1 Variables from the bootstrap, plus your two:**

```bash
terraform -chdir=infra/bootstrap output -json github_variables |
  jq -r 'to_entries[] | "\(.key) \(.value)"' |
  while read -r name value; do gh variable set "$name" --body "$value" --repo "$REPO"; done
gh variable set AZURE_UNIQUE_SUFFIX --body "$UNIQUE_SUFFIX" --repo "$REPO"
gh variable set TF_BUDGET --repo "$REPO" \
  --body '{amount=150,start_date="2027-01-01T00:00:00Z",contact_emails=["ops@example.com"]}'
```

**7.2 Two environments, from `main` only.** Their names are part of the subjects the identities trust:

```bash
for env in infrastructure production; do
  gh api -X PUT "repos/${REPO}/environments/${env}" \
    -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
  gh api -X POST "repos/${REPO}/environments/${env}/deployment-branch-policies" -f name=main -f type=branch
done
```

To have someone approve each apply or each release, add **Required reviewers** to that environment (they need a public repository, or GitHub Enterprise Cloud: see §1).

**Check:** `gh variable list --repo "$REPO"` lists fourteen variables: the twelve of the bootstrap, `AZURE_UNIQUE_SUFFIX` and `TF_BUDGET`.

---

## 8. First push: the infrastructure

```bash
git add infra .github/workflows/terraform.yml
git commit -m "Infrastructure: Foundry, models, registry, Container Apps, budget"
git push -u origin main
```

*Actions → terraform* checks the code, then plans and applies it in the `infrastructure` environment:

- the Foundry resource `ais-assistant-<suffix>`, with API keys switched off, and its project;
- the deployments `chat` and `judge`, pinned, with automatic upgrades off;
- the registry, the Container Apps environment and the app, with a placeholder image for now;
- Entra ID authentication on every path but `/healthz`;
- the roles, the logs and the budget.

**Hand the pipeline its variables**, from the stack's outputs (your Storage Blob Data role lets you read the state):

```bash
terraform -chdir=infra init -backend-config="storage_account_name=${STATE_ACCOUNT}"
terraform -chdir=infra output -json github_variables |
  jq -r 'to_entries[] | "\(.key) \(.value)"' |
  while read -r name value; do gh variable set "$name" --body "$value" --repo "$REPO"; done
```

This adds `ACR_LOGIN_SERVER`, `AZURE_AI_PROJECT_ENDPOINT`, `AZURE_OPENAI_ENDPOINT`, `CHAT_DEPLOYMENT`, `CONTAINER_APP_DEFAULT_DOMAIN`, `CONTAINER_APP_NAME`, `JUDGE_DEPLOYMENT` and `JUDGE_IS_REASONING_MODEL`. A test in the stack keeps the two lists together equal to what `llm-ci-cd.yml` reads.

**Check** that the address refuses an anonymous caller:

```bash
URL=$(terraform -chdir=infra output -raw assistant_url)
curl -s -o /dev/null -w '%{http_code}\n' "$URL/"
```

It prints `401`.

---

## 9. Second push: the assistant and its pipeline

```bash
git add -A
git commit -m "Assistant, prompt, evaluation set and pipeline"
git push origin main
```

*Actions → llm-ci-cd* runs:

1. `Lint & tests`.
2. `Evaluation gate`: every question of `eval/dataset.jsonl`, answered by `chat` and scored by `judge`, then compared with the `pull_request` profile of `eval/thresholds.yaml`. The report is in the job summary and the `evaluation` artifact.
3. `Release a candidate revision`: one image, pushed to the registry, deployed with no traffic.
4. `Evaluate the candidate revision`: the smoke test (health, refusal without a token, an answer with one, refusal of an invalid request), then the `canary` profile, against the deployed revision.
5. `Promote the candidate`: in the `production` environment, the revision gets all the traffic. The job summary prints the command to roll back.

**Check:**

```bash
curl -s "$URL/healthz"; echo
curl -s -o /dev/null -w '%{http_code}\n' -H 'content-type: application/json' \
  -d '{"question":"How much does the Pro plan cost per month?"}' "$URL/ask"
```

The first answers; the second prints `401`. Only the `eval` identity, and any application you add to `extra_allowed_clients` and give the `Assistant.Ask` role, may call `/ask` ([infrastructure README §7](./README.md#7-operating-it)).

**Protect `main`.** *Settings → Rules → Rulesets → New branch ruleset*, on the default branch:

- **Require a pull request before merging**, with 1 approval (0 if you work alone, because GitHub does not let a pull request's author approve it);
- **Require status checks to pass**, with `Lint & tests`, `Evaluation gate`, `Format, validate, test, lint, scan` and `Plan`;
- **Block force pushes**.

`terraform.yml` runs on every pull request, not only those that change `infra/`, so these checks always report and never leave a pull request waiting.

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| A sign-in fails with `AADSTS700213` (no matching federated identity record) | The subject GitHub sent does not match a trusted one: another branch or environment, or the subject format | Compare the bootstrap output `federated_subjects` with the run; check `oidc_subject_format` and the environment names |
| The first apply fails to create a deployment | No quota for that model in the region, or the version is not offered there | §4. Request quota, then run the workflow again on `main` (`gh workflow run terraform.yml --repo "$REPO" --ref main`); or change `models` in `infra/` |
| The apply's plan stops: `start_date must be the first day of a month` | `TF_BUDGET`'s start date | Nothing was created. Fix the variable, then `gh workflow run terraform.yml --repo "$REPO" --ref main`: a manual run on `main` applies |
| `Evaluation gate` blocks a pull request | A score is under its threshold | By design. The report names the rule and the rows. Fix the prompt or the handbook; change a threshold only in its own reviewed pull request |
| `Evaluate the candidate revision` fails | The deployed revision answers differently from the pull request's run | Users are unaffected: the candidate never had traffic. Read the canary report |
| `Promote the candidate` waits | `production` has required reviewers | A reviewer approves it |

---

## 11. Tear it down

1. Delete the application and its budget, which are in `rg-assistant`:

   ```bash
   az group delete --name rg-assistant --yes
   ```

2. Purge the Foundry resource. Azure keeps a deleted one for a while (soft delete), and its subdomain stays taken until it is purged:

   ```bash
   az cognitiveservices account purge --name "ais-assistant-${UNIQUE_SUFFIX}" \
     --resource-group rg-assistant --location "$LOCATION"
   ```

3. Remove the two locks (on the state account and on its audit workspace), then the state's resource group, with the identities in it:

   ```bash
   az lock delete --ids $(az lock list --resource-group rg-assistant-tfstate --query '[].id' -o tsv)
   az group delete --name rg-assistant-tfstate --yes
   ```

4. Delete the API's app registration: `az ad app delete --id "$(gh variable get API_CLIENT_ID --repo "$REPO")"`.

---

## Appendix: every variable and secret

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` | Repository variables | §7.1 (bootstrap output) | Your tenant and subscription | Both workflows' sign-in; `TF_VAR_tenant_id`, `TF_VAR_subscription_id` |
| `AZURE_TF_PLAN_CLIENT_ID`, `AZURE_TF_APPLY_CLIENT_ID` | Repository variables | §7.1 | The `tf-plan` and `tf-apply` identities | `terraform.yml` |
| `AZURE_EVAL_CLIENT_ID` | Repository variable | §7.1 | The `eval` identity | `llm-ci-cd.yml`: evaluations, smoke test |
| `AZURE_DEPLOY_CLIENT_ID` | Repository variable | §7.1 | The `deploy` identity | `llm-ci-cd.yml`: release, promote |
| `AZURE_LOCATION` | Repository variable | §7.1 | Your region | For reference; the resources take it from their resource group |
| `AZURE_RESOURCE_GROUP` | Repository variable | §7.1 | `rg-assistant` | Both workflows; `TF_VAR_resource_group_name` |
| `AZURE_NAME` | Repository variable | §7.1 | `assistant` | `TF_VAR_name` |
| `API_CLIENT_ID` | Repository variable | §7.1 | The API's app registration | `TF_VAR_api_client_id` |
| `API_SCOPE` | Repository variable | §7.1 | `api://<API_CLIENT_ID>/.default` | `llm-ci-cd.yml`: the token the smoke test and canary use |
| `TF_STATE_STORAGE` | Repository variable | §7.1 | Your state account | `terraform.yml`, `init` |
| `AZURE_UNIQUE_SUFFIX` | Repository variable | You, §7.1 | Your suffix | `TF_VAR_unique_suffix` |
| `TF_BUDGET` | Repository variable | You, §7.1 | HCL object | `TF_VAR_budget` |
| `AZURE_OPENAI_ENDPOINT`, `AZURE_AI_PROJECT_ENDPOINT` | Repository variables | §8 (stack output) | The Foundry endpoints | `llm-ci-cd.yml`: evaluations |
| `CHAT_DEPLOYMENT`, `JUDGE_DEPLOYMENT`, `JUDGE_IS_REASONING_MODEL` | Repository variables | §8 | `chat`, `judge`, `true` | `llm-ci-cd.yml` |
| `ACR_LOGIN_SERVER` | Repository variable | §8 | The registry's address | `llm-ci-cd.yml`: release |
| `CONTAINER_APP_NAME`, `CONTAINER_APP_DEFAULT_DOMAIN` | Repository variables | §8 | The app and its environment's domain | `llm-ci-cd.yml`: release, candidate address, promote |
| — | Secret | — | None: OIDC and managed identities | — |
