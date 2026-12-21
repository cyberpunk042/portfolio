# Tutorial · DevOps · Startup: from an empty repository to a deployed service on Google Cloud Run

**What you will have at the end.** A GitHub repository of your own that holds a small web service, its Terraform code and two workflows. Every pull request is checked and planned. Every merge to `main` applies the infrastructure if it changed, then builds the service, deploys it to Cloud Run with no traffic, smoke-tests it, and only then sends it traffic. No password, key or token is stored anywhere: GitHub signs in to Google Cloud with short-lived tokens.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/devops/startup/README.md) and the [infrastructure README](./README.md) explain what each piece does and why. This page is the order to do things in, with the command that gives every value and the way to check each step worked. Where the pipeline README shows `gcloud` commands for the same setup, follow this page instead: here, Terraform creates all of it.

**Time and cost.** About an hour the first time. Cloud Run, Artifact Registry and the state bucket cost a few cents a month at this size; Cloud Run scales to zero when nobody calls it. Section 11 removes everything.

**Who does what.** One person can do all of it, with:

| Role | Needed for | Rights |
|---|---|---|
| Google Cloud administrator | §4–§6 | **Owner** of the project (or Project IAM Admin, Service Usage Admin, Workload Identity Pool Admin, Storage Admin), and a billing account to attach |
| GitHub repository administrator | §2, §7, §9 | **Admin** on the repository |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `gcloud`, `gh`, `terraform`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| IAM (identity and access management) | Google Cloud's permissions: which identity may do what, on which resource. |
| Service account | A Google Cloud identity for a program rather than a person. |
| ADC (Application Default Credentials) | Where Google's libraries, Terraform included, find your sign-in on your machine. `gcloud auth application-default login` writes it. |
| OIDC (OpenID Connect), WIF (Workload Identity Federation) | GitHub gives each run a short-lived OIDC token saying which repository and branch it comes from. WIF lets Google Cloud accept that token instead of a key. |
| Repository variable, environment | Non-secret settings a workflow reads as `vars.NAME`. A GitHub environment is a named gate (here: `infrastructure`, `production`) with its own rules, such as "only from `main`". |
| Terraform state, bootstrap | Terraform's record of what it manages, kept in a Cloud Storage bucket. The bootstrap is the part an administrator applies once by hand: the bucket's settings and the identities the workflows use. |
| JSON (JavaScript object notation) | The text format of `gh api` and `terraform output -json`, read here with `jq`. |

---

## 1. Before you start

**Accounts.** A GitHub account (its plan decides whether the repository can be private: see **GitHub plan** below) and a Google Cloud account with a billing account.

**GitHub plan.** §2 creates a **private** repository. In a private repository, the environments and their `main`-only rule (§7.2), and the ruleset that protects `main` (§9), need GitHub Pro, Team or Enterprise: GitHub Free offers them in public repositories only. **Required reviewers** on an environment, an option this tutorial mentions, need a public repository unless you have GitHub Enterprise Cloud. On GitHub Free, create the repository with `--public` instead of `--private`: anyone can then read the code, but nothing secret is stored in it, because the workflows sign in to Google Cloud through OIDC. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

**Tools**, on your machine. Each line's last column checks it:

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| Google Cloud CLI (`gcloud`) | any recent | [cloud.google.com/sdk](https://cloud.google.com/sdk/docs/install) | `gcloud --version` |
| Terraform | 1.17.x (the workflows pin 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |
| Node.js | 26 (only to run the service locally, §8) | [nodejs.org](https://nodejs.org/) | `node --version` |

---

## 2. Create the repository and put the code in it

**2.1 Create an empty private repository** and clone it. Replace `my-org/my-service` with your owner (your user name or an organisation) and a repository name:

```bash
gh auth login
gh repo create my-org/my-service --private --clone
cd my-service
git branch -M main   # the workflows deploy from main, whatever your Git's default branch name
```

**2.2 Copy the example files.** Clone this portfolio next to it (read-only; nothing is pushed there), then copy the pipeline, the infrastructure, and the starter service:

```bash
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
P=../portfolio/catalog
mkdir -p .github/workflows
cp "$P/pipelines/devops/startup/.github/workflows/ci-cd.yml" .github/workflows/
cp "$P/pipelines/devops/startup/.github/dependabot.yml" .github/
cp "$P/pipelines/devops/startup/Dockerfile" "$P/pipelines/devops/startup/.dockerignore" .
cp -R "$P/pipelines/devops/startup/scripts" .
cp "$P/infrastructure/devops/startup/.github/workflows/terraform.yml" .github/workflows/
cp -R "$P/infrastructure/devops/startup/infra" .
```

**2.3 The application.** The pipeline builds whatever Node.js service is at the root of the repository, as long as it meets the [pipeline's contract](../../../pipelines/devops/startup/README.md#5-repository-contract). If you do not have one yet, copy the [starter service](../../../starters/node-service/README.md), which meets it and is tested in this portfolio's CI:

```bash
cp -R "$P/starters/node-service/." .
rm README.md   # the starter's own README; write yours later
```

Your repository now looks like this:

```text
.
├── .github/
│   ├── dependabot.yml
│   └── workflows/
│       ├── ci-cd.yml        # build, deploy dark, smoke-test, shift traffic
│       └── terraform.yml    # check, plan, apply infra/
├── infra/
│   ├── bootstrap/           # applied once by you, by hand (§6)
│   ├── tests/
│   └── *.tf                 # registry, identities, Cloud Run service
├── scripts/smoke-test.sh
├── src/, test/, migrations/, package.json, package-lock.json, …   # the starter
├── Dockerfile
└── .dockerignore
```

**Do not push yet.** The workflows need the variables of §7 first; pushing now would start runs that fail.

---

## 3. Collect your values

Every value this tutorial needs, where it comes from, and where it goes. Write them once in a file outside the repository and load it in every terminal you use for this tutorial:

```bash
cat > ~/devops-startup.env <<'EOF'
# Google Cloud
export PROJECT_ID="my-service-prod-123"          # 6–30 characters, globally unique; you choose it (§4)
export REGION="northamerica-northeast1"          # any Cloud Run region close to your users
export BILLING_ACCOUNT="000000-000000-000000"    # gcloud billing accounts list
export BUCKET="${PROJECT_ID}-tfstate"            # the state bucket; globally unique
# GitHub
export REPO="my-org/my-service"                  # owner/name of the repository from §2
EOF
source ~/devops-startup.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| `PROJECT_ID` | The Google Cloud project that will hold everything | You choose it; `gcloud projects list` shows existing ones | Bootstrap input `project_id`; repository variable `GCP_PROJECT_ID` (written for you in §7) |
| `REGION` | Where Cloud Run, the registry and the bucket live | `gcloud run regions list` | Bootstrap input `region`; variable `GCP_REGION` |
| `BILLING_ACCOUNT` | Pays for the project | `gcloud billing accounts list` (column `ACCOUNT_ID`) | §4 only |
| `BUCKET` | Where Terraform keeps its state | You choose it; must be globally unique | Bootstrap input `state_bucket`; variable `TF_STATE_BUCKET` |
| Repository numeric IDs | What Google Cloud trusts: names can be re-registered by someone else, IDs cannot | `gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | Bootstrap input `github_repository` (§6) |

Everything else (service accounts, the identity provider, the registry) is **created** by Terraform and handed to GitHub from its outputs. You never type those.

**Secrets: none.** This example needs no GitHub secret: both workflows sign in with OIDC.

---

## 4. Create the project and sign in

```bash
gcloud auth login
gcloud projects create "$PROJECT_ID"
gcloud billing projects link "$PROJECT_ID" --billing-account="$BILLING_ACCOUNT"
gcloud config set project "$PROJECT_ID"
```

The bootstrap enables the APIs it needs itself (`infra/bootstrap/services.tf`), but Terraform needs these three to be able to start:

```bash
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com storage.googleapis.com
```

Terraform does not use `gcloud`'s own sign-in; it reads ADC. Write it, and bill its API quota to this project:

```bash
gcloud auth application-default login
gcloud auth application-default set-quota-project "$PROJECT_ID"
```

**Check:** `gcloud config get-value project` prints your project ID.

---

## 5. Create the state bucket

The one thing Terraform cannot create for itself is where it stores its state:

```bash
gcloud storage buckets create "gs://${BUCKET}" --project="$PROJECT_ID" --location="$REGION" \
  --uniform-bucket-level-access --public-access-prevention
```

**Check:** `gcloud storage buckets describe "gs://${BUCKET}" --format='value(name)'` prints the bucket name. The bootstrap adopts the bucket on its first apply and turns on versioning and the lifecycle rules ([`infra/bootstrap/state.tf`](./infra/bootstrap/state.tf)).

---

## 6. Apply the bootstrap

The bootstrap creates the trust between GitHub and Google Cloud and the two identities Terraform runs as in CI: `tf-plan` (read-only, any branch) and `tf-apply` (from `main` only). You apply it from your machine, because no workflow may change its own permissions.

```bash
terraform -chdir=infra/bootstrap init -backend-config="bucket=${BUCKET}"
```

```bash
terraform -chdir=infra/bootstrap apply \
  -var="project_id=${PROJECT_ID}" -var="region=${REGION}" -var="state_bucket=${BUCKET}" \
  -var="github_repository=$(gh api "repos/${REPO}" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')"
```

Read the plan, type `yes`. It takes a minute or two.

**Check:** `terraform -chdir=infra/bootstrap output -json github_variables` prints seven values, among them `GCP_WIF_PROVIDER` (`projects/<number>/locations/global/workloadIdentityPools/github/providers/github`) and two service-account e-mail addresses.

**If it fails** with `SERVICE_DISABLED` on an API, wait one minute and apply again: newly enabled APIs take a moment to be usable.

---

## 7. Configure GitHub

**7.1 Repository variables for the Terraform workflow**, straight from the bootstrap's outputs. They are identifiers, not secrets:

```bash
terraform -chdir=infra/bootstrap output -json github_variables |
  jq -r 'to_entries[] | "\(.key) \(.value)"' |
  while read -r name value; do gh variable set "$name" --body "$value" --repo "$REPO"; done
```

**Check:** `gh variable list --repo "$REPO"` lists `GCP_PROJECT_ID`, `GCP_PROJECT_NUMBER`, `GCP_REGION`, `GCP_WIF_PROVIDER`, `TF_APPLY_SA`, `TF_PLAN_SA`, `TF_STATE_BUCKET`.

**7.2 Two environments, usable from `main` only.** `infrastructure` gates every apply; `production` gates every deployment. A workflow would create them on first use, but without the branch rule:

```bash
for env in infrastructure production; do
  gh api -X PUT "repos/${REPO}/environments/${env}" \
    -F 'deployment_branch_policy[protected_branches]=false' \
    -F 'deployment_branch_policy[custom_branch_policies]=true'
  gh api -X POST "repos/${REPO}/environments/${env}/deployment-branch-policies" -f name=main -f type=branch
done
```

**Check:** *Settings → Environments* shows both, each with "Deployment branches: `main`". To have someone approve each production deployment, add **Required reviewers** there (they need a public repository, or GitHub Enterprise Cloud: see §1); no workflow change is needed.

---

## 8. First push: the infrastructure

Push in two steps, so that each workflow finds what it needs. First the infrastructure alone:

```bash
git add infra .github/workflows/terraform.yml
git commit -m "Infrastructure: registry, identities, Cloud Run service"
git push origin main
```

In *Actions → terraform*, the run checks the code (format, validate, tests, TFLint, Trivy), then applies it from the `infrastructure` environment. It creates the image registry, the deploy and runtime service accounts, and the Cloud Run service `web`, which first runs Google's sample "hello" image.

**Check:**

```bash
gcloud run services describe web --region="$REGION" --format='value(status.url)'
```

Open that URL: Google's "It's running!" page.

**Then hand the pipeline its variables**, from the application stack's outputs. Reading them needs the same state bucket:

```bash
terraform -chdir=infra init -backend-config="bucket=${BUCKET}"
terraform -chdir=infra output -json github_variables |
  jq -r 'to_entries[] | "\(.key) \(.value)"' |
  while read -r name value; do gh variable set "$name" --body "$value" --repo "$REPO"; done
```

This adds `CLOUD_RUN_RUNTIME_SA`, `CLOUD_RUN_SERVICE`, `GAR_REPOSITORY` and `GCP_DEPLOY_SA`, and rewrites three you already have with the same values. A test in [`infra/tests/app.tftest.hcl`](./infra/tests/app.tftest.hcl) pins this output to exactly the seven names [`ci-cd.yml`](../../../pipelines/devops/startup/.github/workflows/ci-cd.yml) reads.

---

## 9. Second push: the service and its pipeline

Before pushing, run the checks the pipeline will run (optional, needs Node.js 26):

```bash
npm ci && npm run lint && npm run typecheck && npm test
```

```bash
git add -A
git commit -m "Service and delivery pipeline"
git push origin main
```

In *Actions → ci-cd*: `verify` (lint, types, tests), then `Build & push image`, then `Deploy to production`: a new revision with **no traffic**, the smoke test against its private URL, and only then 100 % of the traffic.

**Check:**

```bash
URL=$(gcloud run services describe web --region="$REGION" --format='value(status.url)')
curl -s "$URL/health"; echo
curl -s "$URL/"; echo
```

You should read `{"status":"ok"}` and the starter's greeting. The run's summary shows the image digest that was deployed.

**Protect `main`.** *Settings → Rules → Rulesets → New branch ruleset*, target the default branch, and enable: **Require a pull request before merging** (1 approval; 0 if you work alone, because GitHub does not let a pull request's author approve it), **Require status checks to pass** with `verify` and `Format, validate, test, lint, scan`, and **Block force pushes**. From now on, every change goes through a pull request: its run shows the Terraform plan in the job summary, and the merge deploys.

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| `terraform` run: `Error: google: could not find default credentials` locally | ADC not written | §4, `gcloud auth application-default login` |
| A workflow's Google sign-in step: `Permission 'iam.serviceAccounts.getAccessToken' denied` | The run is not from this repository's `main`, or the variables point to another project | Applies and deployments run from `main` only, by design. Compare `GCP_WIF_PROVIDER` with the bootstrap's output |
| `terraform` run: `Error 403 … storage.objects.list` on init | `TF_STATE_BUCKET` is wrong, or the bootstrap was not applied | `gh variable list`; re-run §6 |
| `ci-cd` build: `denied: Permission "artifactregistry.repositories.uploadArtifacts"` | Pipeline variables not set yet | The second half of §8 |
| `ci-cd` deploy: the smoke test fails | The new revision does not answer `/health` with 200 | Traffic stays on the previous revision. Read the revision's logs: `gcloud run services logs read web --region="$REGION"` |
| `npm ci` fails in `verify` | `package-lock.json` missing or out of date | Run `npm install` locally and commit the lock file |

---

## 11. Tear it down

The service has deletion protection, so removing it is two reviewed changes, as the [infrastructure README](./README.md#7-operating-it) describes. To delete everything this tutorial created, at once:

```bash
gcloud projects delete "$PROJECT_ID"
```

This removes the project and everything in it (after a 30-day recovery window). Then delete the GitHub repository if you no longer need it: `gh repo delete "$REPO"`.

---

## Appendix: every variable and secret

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `GCP_PROJECT_ID` | Repository variable | §7.1, from the bootstrap's output | Your project ID | Both workflows |
| `GCP_PROJECT_NUMBER` | Repository variable | §7.1 | The project's number | Nothing yet; kept for tools that need it |
| `GCP_REGION` | Repository variable | §7.1 | Your region | Both workflows |
| `GCP_WIF_PROVIDER` | Repository variable | §7.1 | The identity provider's full name | Both workflows' Google sign-in |
| `TF_PLAN_SA` | Repository variable | §7.1 | `tf-plan@…` | `terraform.yml`, plans |
| `TF_APPLY_SA` | Repository variable | §7.1 | `tf-apply@…` | `terraform.yml`, applies |
| `TF_STATE_BUCKET` | Repository variable | §7.1 | Your bucket name | `terraform.yml`, `init` |
| `GCP_DEPLOY_SA` | Repository variable | §8, from the stack's output | `gha-deployer@…` | `ci-cd.yml`, build and deploy |
| `CLOUD_RUN_RUNTIME_SA` | Repository variable | §8 | `web-runtime@…` | `ci-cd.yml`, the identity the service runs as |
| `CLOUD_RUN_SERVICE` | Repository variable | §8 | `web` | `ci-cd.yml` |
| `GAR_REPOSITORY` | Repository variable | §8 | `apps` | `ci-cd.yml`, the image path |
| — | Secret | — | None: OIDC, no keys | — |
