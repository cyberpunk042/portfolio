# Tutorial · MLOps · Enterprise: four projects, two private GPU clusters, ephemeral runners and GitOps serving, under change control

**What you will have at the end.** Three GitHub repositories in one organisation:

- an **infrastructure repository**, with the Terraform code, its policies and three workflows;
- an **ML repository**, with the churn model, its data pointer and its pipeline;
- a **GitOps repository**, which Argo CD reads to know what the serving cluster runs.

From them, in four Google Cloud projects:

- `security`: the encryption keys, the Terraform state and every identity;
- `ml`: the image registry, the training-data store (DVC remote), MLflow and the inference samples;
- `training`: a private cluster with GPU nodes, where pull requests and releases train on short-lived runners;
- `serving`: a private cluster where KServe serves the model, deployed by Argo CD from the GitOps repository.

How changes are controlled:

- **The model.** A merge trains on a GPU runner, gates the model on quality and fairness, signs and registers it, deploys it to staging through a GitOps commit, waits for the **model risk team**, then sends it 10 % of production traffic. A later canary analysis promotes it or rolls it back.
- **The training side.** A merge on the infrastructure repository applies it.
- **The `ml` and `serving` sides.** They are applied only by `production.yml`: a change ticket, the freeze calendar, and a **change approver** who did not start the run.
- **Everything.** Every plan is checked against written rules; a nightly run opens an issue when anything differs from the code.
- **Keys.** No Google Cloud key exists outside Google. The stored secrets are GitHub App private keys (§7 and §9 say where each one lives, and why).

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/mlops/enterprise/README.md) and the [infrastructure README](./README.md) explain every control and why it exists. This page gives the order to do things in, the command that produces every value, and how to check each step. It follows the infrastructure README's [§6.6 order](./README.md#66-first-apply-in-order).

**Time and cost.** A full day the first time, spread over several people. This is not a trial setup: two regional GKE clusters, with a serving pool of at least three nodes, Cloud NAT in both, and a regional (highly available) Cloud SQL instance run all the time. GPU nodes start only for training jobs. Estimate it in the [Google Cloud pricing calculator](https://cloud.google.com/products/calculator) before you start. Section 12 removes everything.

**Who does what.** This tier separates duties on purpose; no single person can take a change to production.

| Role | Needed for | Rights |
|---|---|---|
| Google Cloud administrator | §4–§6, §8, §12 | Can create projects under the organisation and is **Owner** of the four |
| GitHub organisation owner | §2, §7, §8.2, §9 | Creates repositories and teams, registers organisation-owned GitHub Apps |
| Platform team (`ml-platform-team`) | Every pull request | Code owners of the infrastructure repository |
| Security team (`security-team`) | Pull requests on `bootstrap/`, `policy/`, `.github/`, `scripts/`, `modules/arc/` | Code owners there |
| Change approvers (`change-approvers`) | Every `production.yml` run | Approve `infra-ml` and `infra-serving`; own `ml/`, `serving/` and the freeze calendar |
| Model risk team (`model-risk`) | Every model release | Approve `model-risk-review`; own the release criteria in the ML repository |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `gcloud`, `gh`, `terraform`, `kubectl`, `uv`, `dvc`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| ML (machine learning), MLOps (machine-learning operations) | ML: software that learns a rule from examples. MLOps: training, checking, shipping and watching models as reliably as ordinary code. |
| DVC (Data Version Control), MLflow | DVC versions the training data outside Git, in a bucket (the remote). MLflow is the model registry: numbered versions, with the aliases `@challenger` and `@champion`. |
| GKE (Google Kubernetes Engine), GPU (graphics processing unit) | Google's managed Kubernetes. A GPU speeds up training; their nodes scale from zero. |
| NVIDIA (the GPU maker), L4 | The training pool's GPU: an NVIDIA L4. |
| NAT (network address translation) | Cloud NAT lets the clusters' private nodes reach the internet (GitHub, for the runners) without being reachable from it. |
| DNS (Domain Name System) endpoint | The clusters' only way in: an address where Google checks IAM before Kubernetes sees the request. There is no public IP endpoint. |
| KMS (Key Management Service), CMEK (customer-managed encryption keys) | Google's key service; data encrypted with your keys, in the `security` project. |
| IAM (identity and access management), service account | Google Cloud's permissions; an identity for a program rather than a person. |
| ADC (Application Default Credentials) | Where Google's libraries, Terraform and DVC included, find your sign-in on your machine. |
| OIDC (OpenID Connect), WIF (Workload Identity Federation) | GitHub gives each run a short-lived OIDC token naming its repository, branch and environment; WIF lets Google Cloud accept it instead of a key. |
| ARC (Actions Runner Controller), runner group, scale set | ARC starts a GitHub runner in a cluster for one job, then removes it. A scale set is one group of such runners; an organisation runner group decides which repositories and workflows may use it. |
| Argo CD, GitOps, KServe | Argo CD makes the cluster match the GitOps repository. KServe serves models as `InferenceService` objects, and supports canaries. |
| GitHub App, client ID, App ID, installation ID, private key | An identity you register on GitHub, with chosen permissions, installed on chosen repositories or the whole organisation. It signs in with its private key (a `.pem` file). The workflows name it by client ID; ARC and Argo CD by App ID and installation ID. |
| Repository variable, secret, environment, ruleset, merge queue | `vars.NAME`, `secrets.NAME`; an environment is a named gate with its own rules; a ruleset is the rules on `main`; the merge queue tests each pull request on top of the others before it merges. |
| Terraform state, root, bootstrap, Conftest | State is Terraform's record of what it manages; a root is a folder applied as one unit; the bootstrap is the root an administrator applies by hand. Conftest checks every plan against the rules in `policy/`. |
| CHG (change ticket), UTC (coordinated universal time) | A change ticket number, `CHG` and seven digits, from your change management tool. The freeze calendar is in UTC. |
| JSON (JavaScript object notation), CSV (comma-separated values) | The text formats of `gh api` output, and of the training data and inference samples. |

---

## 1. Before you start

**GitHub plan: GitHub Enterprise Cloud.** The repositories are **private** (§2) and use required reviewers on the production environments, code owners, rulesets and a merge queue. In a private repository, required reviewers and the merge queue are offered only by GitHub Enterprise Cloud. A GitHub Free or Team organisation can follow this tutorial only with public repositories. Public repositories show the code to anyone. The GitHub App keys stay encrypted environment secrets: GitHub passes no secret to a workflow started from a fork, and these environments accept `main` only. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans), [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) and [merge queues](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue).

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| Google Cloud CLI | any recent | [cloud.google.com/sdk](https://cloud.google.com/sdk/docs/install) | `gcloud --version` |
| GKE sign-in plugin | — | `gcloud components install gke-gcloud-auth-plugin` | `gke-gcloud-auth-plugin --version` |
| `kubectl` | any recent | `gcloud components install kubectl` | `kubectl version --client` |
| Terraform | 1.17.x (the workflows pin 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `uv` | 0.13 (the workflows pin 0.13.16) | [docs.astral.sh/uv](https://docs.astral.sh/uv/getting-started/installation/) | `uv --version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |

**The region must offer the GPU.** The training cluster's GPU pool uses NVIDIA L4. List the zones of your region that have it:

```bash
gcloud compute accelerator-types list --filter="name=nvidia-l4 AND zone~^northamerica-northeast1"
```

If none are listed, choose another region. GPU quota is per project and per region: after §4, check *IAM & Admin → Quotas* in the training project for the NVIDIA L4 GPU, and request at least 4 if the limit is lower (the GPU pool scales from 0 to 4 nodes).

---

## 2. Create the repositories and teams

**2.1 Teams.** The code owners files and the gates name teams. Create them in your organisation, each with **write** access to the repositories it owns (a code owner must be able to write):

```bash
ORG=my-org
for t in ml-platform-team security-team change-approvers model-risk sre security ml-platform; do
  gh api -X POST "orgs/$ORG/teams" -f name="$t" -f privacy=closed
done
```

Add the people to each team on GitHub. Use your existing teams instead if you have them, and use their slugs everywhere this page names a team.

**2.2 Three private repositories, with Actions turned off:**

```bash
gh repo create "$ORG/ml-infrastructure"   --private --clone
gh repo create "$ORG/churn-model"         --private --add-readme
gh repo create "$ORG/platform-deployments" --private --add-readme
for r in ml-infrastructure churn-model platform-deployments; do
  gh api -X PUT "repos/$ORG/$r/actions/permissions" -F enabled=false
done
for t in ml-platform-team security-team change-approvers; do
  gh api -X PUT "orgs/$ORG/teams/$t/repos/$ORG/ml-infrastructure" -f permission=push
done
for t in model-risk sre security ml-platform; do
  gh api -X PUT "orgs/$ORG/teams/$t/repos/$ORG/churn-model" -f permission=push
done
```

If you already run the [DevOps · Enterprise](../../devops/enterprise/README.md) pair, its `platform-deployments` repository follows the same `apps/<app>/overlays/<env>` layout and can be the GitOps repository here.

**2.3 Fill the infrastructure repository:**

```bash
cd ml-infrastructure && git branch -M main
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
cp -R ../portfolio/catalog/infrastructure/mlops/enterprise/. .
rm catalog.yaml TUTORIAL.md   # portfolio metadata; keep README.md as your documentation
sed -i.bak "s/@ORG\//@${ORG}\//g" .github/CODEOWNERS && rm .github/CODEOWNERS.bak
```

The other example values (`# EXAMPLE`) are App and team IDs that do not exist yet; you replace them in §8 and §9, through pull requests.

**2.4 Your freeze calendar.** [`change-freezes.tsv`](./change-freezes.tsv) is the example company's: it freezes production changes from 2026-12-18 22:00 to 2027-01-05 13:00 UTC, and on 31 March 2027. While a freeze is on, `production.yml` refuses to apply (§10). Replace the lines with your company's freezes, or with none, before you push: from §6 on, changing it takes a change approver's review.

**2.5 Push it**, before the bootstrap, which turns on the `main` ruleset (code owner review, `terraform-ok`, merge queue):

```bash
git add -A
git commit -m "Infrastructure: bootstrap, ml, training, serving, policy"
git push -u origin main
```

---

## 3. Collect your values

```bash
cat > ~/mlops-enterprise.env <<'EOF'
export ORG="my-org"
export SECURITY="acme-ml-security"   # project IDs: 6–30 characters, globally unique
export ML="acme-ml"
export TRAINING="acme-ml-training"
export SERVING="acme-ml-serving"
export REGION="northamerica-northeast1"
export BILLING_ACCOUNT="000000-000000-000000"
export GCP_ORG_ID="123456789012"     # gcloud organizations list
export BUCKET="${SECURITY}-tfstate"
export INFRA_REPO="$ORG/ml-infrastructure"
export ML_REPO="$ORG/churn-model"
export GITOPS_REPO="platform-deployments"   # a name: same owner
EOF
source ~/mlops-enterprise.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| Four project IDs | One per trust boundary | You choose them | Bootstrap input `projects`; variable `GCP_PROJECTS` |
| `GCP_ORG_ID` | Your Google Cloud organisation | `gcloud organizations list` | §4 only |
| `REGION` | Everything regional | The check of §1 | Bootstrap input `region`; variable `GCP_REGION` |
| `BUCKET` | Terraform's state, in `security`, created by the bootstrap | You choose it | Bootstrap input `state_bucket`; variable `TF_STATE_BUCKET` |
| Repository numeric IDs | What Google Cloud trusts | `gh api repos/OWNER/REPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | Bootstrap inputs `infra_repository`, `ml_repository`; variable `ML_REPOSITORY` |
| GitOps repository name | Where Argo CD reads and the pipeline commits | Its name | Bootstrap input `gitops_repository`; variables `GITOPS_REPOSITORY` |
| Change approvers' team ID | Who approves `ml` and `serving` changes | `gh api "orgs/$ORG/teams/change-approvers" --jq .id` | Bootstrap input `change_approvers`; variable `CHANGE_APPROVERS` |
| Model risk team ID | Who approves each model | `gh api "orgs/$ORG/teams/model-risk" --jq .id` | `ml/github/terraform.tfvars`: `model_risk_reviewers` |
| Six GitHub Apps | §7, §8.2, §9.1 | GitHub, when you register them | The appendix |

---

## 4. Create the projects and sign in

```bash
gcloud auth login
for p in "$SECURITY" "$ML" "$TRAINING" "$SERVING"; do
  gcloud projects create "$p" --organization="$GCP_ORG_ID"
  gcloud billing projects link "$p" --billing-account="$BILLING_ACCOUNT"
done
gcloud config set project "$SECURITY"
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com
gcloud auth application-default login
gcloud auth application-default set-quota-project "$SECURITY"
```

The bootstrap enables every other API, in all four projects (`bootstrap/services.tf`). **Check:** `gcloud projects list --filter="parent.id=$GCP_ORG_ID"` lists the four.

---

## 5. Write the bootstrap's inputs

`bootstrap/terraform.tfvars` is git-ignored: it names your projects and is applied by hand.

```bash
IDS='{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'
cat > bootstrap/terraform.tfvars <<EOF
infra_repository  = $(gh api "repos/$INFRA_REPO" --jq "$IDS")
ml_repository     = $(gh api "repos/$ML_REPO" --jq "$IDS")
gitops_repository = "$GITOPS_REPO"
projects = { security = "$SECURITY", ml = "$ML", training = "$TRAINING", serving = "$SERVING" }
region       = "$REGION"
state_bucket = "$BUCKET"
change_approvers = { teams = [$(gh api "orgs/$ORG/teams/change-approvers" --jq .id)] }
EOF
cat bootstrap/terraform.tfvars
```

Compare it with [`terraform.tfvars.example`](./bootstrap/terraform.tfvars.example); the repository lines are JSON objects, which Terraform's language accepts. Two optional inputs:

- `kms_protection_level = "HSM"` keeps every key in a hardware security module (billed per key version). The default is `SOFTWARE`. Changing it later creates new keys.
- `subject_format = "legacy"` for repositories that have not opted in to immutable OIDC subjects. Repositories created now have them.

---

## 6. Apply the bootstrap

The bootstrap creates the state bucket itself, encrypted with its own key, so its first apply keeps its state on your machine, and then moves it into that bucket.

**6.1 First apply, local state:**

```bash
printf 'terraform {\n  backend "local" {}\n}\n' > bootstrap/backend_override.tf
export GITHUB_TOKEN="$(gh auth token)"   # your token: admin of the infrastructure repository
terraform -chdir=bootstrap init
terraform -chdir=bootstrap apply
```

It creates the key ring `mlops` and its five keys, the state bucket, the identity pool, every service account and grant, the Data Access audit logs, and on the infrastructure repository: the variables, the `infra-ml`, `infra-training` and `infra-serving` environments, and the `main` ruleset with its merge queue. Read the plan, then type `yes`.

**6.2 Move the state into the bucket:**

```bash
rm bootstrap/backend_override.tf
terraform -chdir=bootstrap init -migrate-state -backend-config="bucket=${BUCKET}"
```

Answer `yes`. **Check** that the state is there, then delete the local copies:

```bash
gcloud storage ls "gs://${BUCKET}/bootstrap/"
rm bootstrap/terraform.tfstate bootstrap/terraform.tfstate.backup
unset GITHUB_TOKEN
```

**Check the variables:** `gh variable list --repo "$INFRA_REPO"` lists `CHANGE_APPROVERS`, `GCP_PROJECTS`, `GCP_REGION`, `GCP_WIF_PROVIDER`, `GITOPS_REPOSITORY`, `ML_REPOSITORY`, `OIDC_SUBJECT_FORMAT`, `TF_PLAN_SA` and `TF_STATE_BUCKET`. Each `infra-*` environment has its own `TF_APPLY_SA`.

---

## 7. The two GitHub Apps for Terraform

`ml/github` manages the **ML repository** (variables, environments, ruleset) and the organisation's **runner groups**. A workflow's own token cannot reach either. A pull request can edit the workflow, so the key a pull-request job can reach must be read-only.

**7.1 Register them.** *Organisation settings → Developer settings → GitHub Apps → New GitHub App*, Webhook **Active** cleared, **Only on this account**:

| App | Repository permissions | Organisation permissions |
|---|---|---|
| `ml-infra-reader` | Administration, Environments, Variables: **Read-only** | Self-hosted runners: **Read-only** |
| `ml-infra-writer` | The same three: **Read and write** | Self-hosted runners: **Read and write** |

**7.2** For each, note the **Client ID** (`Iv…`; not the App ID) and *Generate a private key*. **7.3** Install each on the **ML repository only**. The organisation permission comes with the installation, whichever repositories it is narrowed to.

**7.4 Hand them over.** The writer's key goes on `infra-ml` only: `ml/github` is the one root that writes to GitHub.

```bash
gh variable set GH_PLAN_APP_CLIENT_ID  --body "Iv23li…reader" --repo "$INFRA_REPO"
gh variable set GH_APPLY_APP_CLIENT_ID --body "Iv23li…writer" --repo "$INFRA_REPO"
gh secret set GH_PLAN_APP_KEY --repo "$INFRA_REPO" < ~/Downloads/my-org-ml-infra-reader.*.private-key.pem
gh secret set GH_APPLY_APP_KEY --env infra-ml --repo "$INFRA_REPO" < ~/Downloads/my-org-ml-infra-writer.*.private-key.pem
```

**Check:** `gh secret list --repo "$INFRA_REPO"` and `gh secret list --env infra-ml --repo "$INFRA_REPO"`. Then delete both `.pem` files.

**Keyless option, preview.** GitHub is previewing a way for an organisation-owned App, installable "Only on this account", to sign in from Actions with the run's OIDC token, after an organisation owner creates a federation policy for it; `actions/create-github-app-token` then needs no private key. It is in public preview, so this example still uses keys.

---

## 8. The training side

**Why this order.** `training/runners` installs software inside the training cluster, so even its plan reads the cluster. Until the cluster exists, any pull request that touches `training/runners` fails its plan, and `terraform-ok` with it. So the cluster comes first, from the code you pushed, and the runner App's IDs follow in a pull request.

**8.1 Apply the training cluster.** Turn on Actions and run the workflow by hand; a manual run plans every root:

```bash
gh api -X PUT "repos/$INFRA_REPO/actions/permissions" -F enabled=true
gh workflow run terraform.yml --repo "$INFRA_REPO" --ref main
```

In *Actions → terraform*, `training-cluster` is planned, checked by Conftest, and applied behind `infra-training`. Then `training-runners` is planned and its apply **stops at "No example values left"**, as intended: its App IDs are still the example's. This workflow never applies the `ml` and `serving` roots; it plans them only on pull requests and in the merge queue.

**Check:** `gcloud container clusters describe training --region "$REGION" --project "$TRAINING" --format='value(status)'` prints `RUNNING`.

**8.2 The training cluster's runner App, in a pull request.** ARC registers runners with its own App, one per cluster, so a key stolen from one cluster cannot register runners in the other's group. Register `ml-training-runners`: no repository permissions, organisation permission **Self-hosted runners: Read and write**, Webhook cleared, **Only on this account**. Install it on the **organisation** (all repositories). Note two numbers:

- the **App ID**: `gh api "apps/<app-slug>" --jq .id`;
- the **installation ID**: the number at the end of the installation's settings address, `github.com/organizations/<org>/settings/installations/<id>`.

Generate a private key, and keep the `.pem` until §8.3. In `training/runners/terraform.tfvars`, set `runner_app.id` and `runner_app.installation_id`, and delete both `# EXAMPLE` comments:

```bash
git switch -c training-runner-app
git commit -am "training/runners: the runner App's IDs"
git push -u origin training-runner-app
gh pr create --repo "$INFRA_REPO" --fill
```

`terraform.yml` runs the checks, plans the affected root read-only, checks the plan with Conftest, and reports `terraform-ok`. A code owner approves; **Merge when ready** puts it in the merge queue, which runs the same checks on `main` plus your change, then merges. On `main`, `training-runners` is applied behind `infra-training`.

**8.3 Give ARC its key.** The apply created three Secret Manager secrets; add the key to the third:

```bash
terraform -chdir=training/runners init -backend-config="bucket=${BUCKET}" >/dev/null
terraform -chdir=training/runners output private_key_secret
gcloud secrets versions add arc-ml-training-private-key --project "$TRAINING" \
  --data-file ~/Downloads/<training-runner-app>.private-key.pem
```

Then delete the `.pem` file. It reaches the cluster within the secret sync interval (120 seconds).

**Check:**

```bash
gcloud container clusters get-credentials training --region "$REGION" --project "$TRAINING" --dns-endpoint
kubectl get pods -n arc-system
```

The controller and the listener of `ml-training` are `Running`. The scale set registers into the organisation runner group `ml-training`, which `ml/github` creates in §9: until then, the listener cannot register. Look at the group under *Organisation settings → Actions → Runner groups* after §9.

---

## 9. The `ml` and `serving` sides, under change control

**9.1 Register the three remaining Apps.** Each: Webhook cleared, **Only on this account**.

| App | Permissions | Installed on | What you note |
|---|---|---|---|
| `ml-deploy-runners` | Organisation: Self-hosted runners **Read and write** | The organisation | App ID, installation ID, private key |
| `gitops-writer` | Repository: Contents **Read and write** | The GitOps repository only | Client ID, private key |
| `argocd-reader` | Repository: Contents **Read-only** | The GitOps repository only | App ID, installation ID, private key |

**9.2 The `ml` side first.** For the reason of §8, `serving/platform` can be planned only once the serving cluster exists; `ml/github` can be planned now. In a pull request, set in `ml/github/terraform.tfvars`:

- `gitops_app_client_id`: `gitops-writer`'s client ID;
- `model_risk_reviewers.teams`: the model risk team's ID (§3);

and delete both `# EXAMPLE` comments. A change approver is a code owner of `ml/`. Once it merges, nothing is applied: these roots wait for `production.yml`.

**9.3 Run the change.** With a ticket from your change management tool:

```bash
gh workflow run production.yml --repo "$INFRA_REPO" --ref main \
  -f change-ticket=CHG0001234 -f roots=ml-and-serving
```

In *Actions → production*, four roots run in order: `ml/platform`, `ml/github`, `serving/cluster`, `serving/platform`. Each is planned and checked by Conftest, then **waits for a change approver** in `infra-ml` or `infra-serving`. The approver reads the plan in the job summary; the person who started the run cannot approve. The freeze calendar is checked again after the approval, then that saved plan is applied. Creating the Cloud SQL instance and the serving cluster takes a while. The last root, `serving/platform`, stops at **No example values left**: its runner App's IDs come next.

**9.4 The serving side, in a second pull request.** In `serving/platform/terraform.tfvars`, set `runner_app.id` and `runner_app.installation_id` to `ml-deploy-runners`'s, and delete the `# EXAMPLE` comments. Its plan now reads the serving cluster. Once it merges:

```bash
grep -rn '# EXAMPLE' --include='*.tfvars' --include='*.tf' .   # on main: must print nothing
gh workflow run production.yml --repo "$INFRA_REPO" --ref main \
  -f change-ticket=CHG0001235 -f roots=serving
```

`serving/cluster` has nothing to change; `serving/platform` installs Argo CD, the namespaces and the `ml-deploy` scale set, after a change approver's review.

**Check:**

```bash
gh variable list --repo "$ML_REPO"
gh api "repos/$ML_REPO/environments" --jq '.environments[].name'
gh api "orgs/$ORG/actions/runner-groups" --jq '.runner_groups[].name'
```

The first lists 14 variables, from `DVC_REMOTE_URL` to `PROMETHEUS_URL`. The second, `model-risk-review`, `production` and `staging`. The third includes `ml-deploy` and `ml-training`.

**9.5 Hand over the remaining keys.** None of them passes through Terraform:

| Key | Goes to | Command |
|---|---|---|
| `ml-deploy-runners` | Secret Manager, `serving` project | `gcloud secrets versions add arc-ml-deploy-private-key --project "$SERVING" --data-file <file>.pem` |
| `gitops-writer` | The ML repository's `staging` and `production` environments: the jobs that commit to the GitOps repository run there | `for e in staging production; do gh secret set GITOPS_APP_PRIVATE_KEY --env "$e" --repo "$ML_REPO" < <file>.pem; done` |
| `argocd-reader` | A Kubernetes Secret in the `argocd` namespace of the serving cluster | Below |

```bash
gcloud container clusters get-credentials serving --region "$REGION" --project "$SERVING" --dns-endpoint
kubectl -n argocd create secret generic gitops-repository \
  --from-literal=type=git \
  --from-literal=url="https://github.com/$ORG/$GITOPS_REPO.git" \
  --from-literal=githubAppID=<argocd-reader App ID> \
  --from-literal=githubAppInstallationID=<its installation ID> \
  --from-file=githubAppPrivateKey=<argocd-reader file>.pem
kubectl -n argocd label secret gitops-repository argocd.argoproj.io/secret-type=repository
```

Then delete all three `.pem` files.

**9.6 The GitOps repository.** Argo CD watches two paths of it:

- `apps/churn/overlays/<env>`: the model's InferenceServices. Copy the layout the pipeline ships:

  ```bash
  cd .. && gh repo clone "$ORG/$GITOPS_REPO" && cd "$GITOPS_REPO"
  cp -R ../portfolio/catalog/pipelines/mlops/enterprise/gitops-repo/apps .
  git add apps && git commit -m "apps/churn: base and overlays" && git push
  ```

- `platform/serving`: the cluster add-ons the pipeline needs, which **this portfolio does not ship**: Knative Serving, KServe in Serverless mode, cert-manager, the Prometheus operator with a Prometheus at `prometheus-operated.monitoring.svc:9090`, and a request-log exporter running as `inference-exporter` in `churn-production` that writes `<YYYY-MM-DD>.csv` to the inference bucket. Your platform team chooses their versions and reviews them in this repository ([infrastructure README §6.5](./README.md#65-platform-add-ons-through-gitops)). Without KServe, no model can be served; without the exporter, the nightly drift check has no samples and fails rather than reporting "no drift".

**Check:** `kubectl -n argocd get applications` lists the Applications, `Synced` once their paths exist.

---

## 10. The first data import and the first model

**10.1 Give the data a source.** The pipeline imports its data from a data platform's export bucket, and re-imports it every Monday. If you have none, create a stand-in in the `ml` project:

```bash
EXPORTS="${ML}-exports"
gcloud storage buckets create "gs://${EXPORTS}" --project="$ML" --location="$REGION" \
  --uniform-bucket-level-access --public-access-prevention
cd .. && gh repo clone "$ML_REPO" && cd churn-model
git switch -c first-model
P=../portfolio/catalog/pipelines/mlops/enterprise
cp -R "$P/." . && git checkout README.md && rm -r catalog.yaml gitops-repo
sed -i.bak "s/@ORG\//@${ORG}\//g" .github/CODEOWNERS && rm .github/CODEOWNERS.bak
uv sync --locked --group pipeline
uv run --no-sync python scripts/make_synthetic_data.py --out /tmp/train.csv
gcloud storage cp /tmp/train.csv "gs://${EXPORTS}/exports/churn/train.csv"
terraform -chdir=../ml-infrastructure/ml/platform init -backend-config="bucket=${BUCKET}" >/dev/null
terraform -chdir=../ml-infrastructure/ml/platform output -json data_platform_grants
```

The last command lists the grants a data platform would give; give them on the stand-in. For each role and member it prints:

```bash
gcloud storage buckets add-iam-policy-binding "gs://${EXPORTS}" --member=<member> --role=<role>
```

**10.2 Import, push and reproduce**, as the administrator, from your machine:

```bash
uv run --no-sync dvc remote add --local --default storage "$(gh variable get DVC_REMOTE_URL --repo "$ML_REPO")"
uv run --no-sync dvc import-url "gs://${EXPORTS}/exports/churn/train.csv" data/train.csv
uv run --no-sync dvc push
uv run --no-sync dvc repro
```

**10.3 Open the pull request**, with Actions on:

```bash
gh api -X PUT "repos/$ML_REPO/actions/permissions" -F enabled=true
git add -A
git status --short     # data/train.csv itself must not be listed
git commit -m "Churn model, data pointer and pipeline"
git push -u origin first-model
gh pr create --repo "$ML_REPO" --fill
```

The two required checks run: `Lint & tests`, and `Reproduce, compare with champion, fairness` on a GPU runner of `ml-training`. Watch the training cluster start a GPU node for it, then remove it. There is no champion yet, so only the floors and the fairness limits apply. A code owner approves, and you merge.

**10.4 Watch the release** in *Actions → ml-release*:

1. `Train, gate, sign, register`, on a GPU runner: the model is registered as `@challenger`, signed.
2. `Verify bundle, build image`: one image, pushed by digest.
3. `Staging (GitOps) and verification`: a commit to the GitOps repository; Argo CD syncs it; `Staging rollout & smoke test`, on an `ml-deploy` runner, waits for the InferenceService and tests it.
4. `Model risk review`: waits for the model risk team.
5. `Production canary (GitOps)`: commits a 10 % canary.

**10.5 Promote it.** Once the canary has served traffic, run the analysis; it promotes the model to 100 % and `@champion`, rolls it back, or says to wait:

```bash
gh workflow run ml-canary.yml --repo "$ML_REPO" --ref main -f model_version=<version> -f mode=auto
```

The version is in the release's summary.

---

## 11. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| An apply stops at **No example values left** | A `# EXAMPLE` comment remains in that root | Replace the value and delete the comment, in a pull request |
| `production.yml` stops at **Change window** | A freeze in `change-freezes.tsv` is on | Wait, or, for a real emergency, run with `emergency: true`: it skips the freeze, never the approval |
| `production.yml` refuses the ticket | It must be `CHG` and seven digits | Use your change ticket's number |
| A plan fails at **Conftest** | The plan breaks a rule of `policy/terraform.rego`: a public cluster, a bucket without CMEK, an Owner grant, deleting a protected resource | The message names the rule and the resource. Change the code; changing the policy is a security team review |
| `reproduce` or `train` waits for a runner forever | No `ml-training` runner registered: the App key is missing (§8.3), or the runner group does not exist yet (§9) | `kubectl -n arc-system logs` on the listener says which |
| A GPU node never starts | No L4 quota in the training project, or no L4 in the zones | §1 |
| `Staging rollout & smoke test` times out | KServe or the GitOps layout is missing, or Argo CD cannot read the GitOps repository | §9.6; `kubectl -n argocd get applications` |
| The nightly drift run fails with exit 2 | No inference samples for that day | The request-log exporter (§9.6) |
| A `drift` issue opens in the infrastructure repository | Something differs from the code, or a merged change was not yet applied by `production.yml` | Revert the manual change, or codify it; run `production.yml` for `ml`/`serving` |

---

## 12. Tear it down

Nothing here is meant to be destroyed by a routine change: the policy refuses deleting clusters, keys, the database, buckets and registries, and they carry `prevent_destroy` or deletion protection. To remove everything, an administrator:

1. Turns off Cloud SQL's own deletion protection: `gcloud sql instances patch mlflow --project="$ML" --no-deletion-protection`.
2. Deletes the four projects: `for p in "$SERVING" "$TRAINING" "$ML" "$SECURITY"; do gcloud projects delete "$p"; done`. Everything in them goes after a 30-day recovery window. Delete `security` last: the others' data is encrypted with its keys.
3. Deletes the two runner groups (*Organisation settings → Actions → Runner groups*), the six GitHub Apps, and the repositories if they are no longer needed.

---

## Appendix: every variable and secret

**The infrastructure repository**

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `GCP_PROJECTS` | Repository variable | Bootstrap | JSON: `id` and `number` of the four projects | `TF_VAR_projects` |
| `GCP_REGION` | Repository variable | Bootstrap | Your region | `TF_VAR_region` |
| `GCP_WIF_PROVIDER` | Repository variable | Bootstrap | The identity provider | Sign-in; `TF_VAR_workload_identity_provider` |
| `ML_REPOSITORY` | Repository variable | Bootstrap | JSON: the ML repository's owner, name and IDs | App token target; `TF_VAR_ml_repository` |
| `GITOPS_REPOSITORY` | Repository variable | Bootstrap | The GitOps repository's name | `TF_VAR_gitops_repository` |
| `CHANGE_APPROVERS` | Repository variable | Bootstrap | JSON: team and user IDs | Published for reference; the gates are in `bootstrap/github.tf` |
| `OIDC_SUBJECT_FORMAT` | Repository variable | Bootstrap | `immutable` or `legacy` | Published for reference |
| `TF_PLAN_SA` | Repository variable | Bootstrap | `tf-plan@<security>…` | Plans |
| `TF_STATE_BUCKET` | Repository variable | Bootstrap | Your bucket | `terraform init` |
| `TF_APPLY_SA` | Environment variable, each `infra-*` | Bootstrap | `tf-apply-<scope>@…` | Applies |
| `GH_PLAN_APP_CLIENT_ID`, `GH_APPLY_APP_CLIENT_ID` | Repository variables | You, §7.4 | The two Apps' client IDs | Plans; the `ml/github` apply |
| `GH_PLAN_APP_KEY` | Repository secret | You, §7.4 | `ml-infra-reader`'s key | Plans |
| `GH_APPLY_APP_KEY` | Environment secret, `infra-ml` only | You, §7.4 | `ml-infra-writer`'s key | The `ml/github` apply |
| `projects`, `region`, `ml_repository`, `gitops_repository`, `workload_identity_provider` | Terraform inputs | The workflows, as `TF_VAR_*` from the variables above | — | Every root that declares them |
| `runner_app`, `gitops_app_client_id`, `model_risk_reviewers` | Terraform inputs | You, committed `terraform.tfvars` (§8.2, §9.2, §9.4) | App and team IDs | `training/runners`, `serving/platform`, `ml/github` |
| `change_approvers` and the other bootstrap inputs | Terraform inputs | You, local `bootstrap/terraform.tfvars` (§5) | — | `bootstrap` |

**The ML repository**

| Name | Kind | Set by | Read by |
|---|---|---|---|
| `GCP_WIF_PROVIDER`, `GCP_ML_READER_SA`, `GCP_ML_TRAINER_SA`, `GCP_DEPLOY_SA` | Repository variables | `ml/github` | Every Google sign-in; reader for pull requests and drift, trainer on `main`, `GCP_DEPLOY_SA` the image builder |
| `MLFLOW_TRACKING_URI`, `DVC_REMOTE_URL`, `INFERENCE_SAMPLE_PREFIX` | Repository variables | `ml/github` | Training, release, canary, drift |
| `GCP_PROJECT_ID`, `GCP_REGION`, `GAR_REPOSITORY` | Repository variables | `ml/github` | The image build |
| `ML_REQUIRE_GPU` | Repository variable | `ml/github` (`require_gpu`, default `true`) | `train` fails without a GPU |
| `GITOPS_APP_CLIENT_ID`, `GITOPS_REPOSITORY` | Repository variables | `ml/github` | The GitOps commits |
| `PROMETHEUS_URL` | Repository variable | `ml/github` | The canary analysis, inside the serving cluster |
| `GITOPS_APP_PRIVATE_KEY` | Environment secret, `staging` and `production` | You, §9.5 | The GitOps commits |

**Outside GitHub:** the two runner Apps' keys in Secret Manager (`arc-ml-training-private-key`, `arc-ml-deploy-private-key`), and Argo CD's in the `gitops-repository` Secret of the serving cluster.
