# Tutorial · DevOps · Enterprise: three accounts, three repositories, GitOps and change control

**What you will have at the end.** Three GitHub repositories:

- an **infrastructure** repository, with the Terraform code;
- an **application monorepo**, with one service under `services/web/`;
- a **GitOps** repository, holding what Argo CD deploys.

Three AWS accounts:

- **shared services**, with the image registry and the roles GitHub signs in to;
- **staging** and **production**, each with a private EKS cluster, Argo CD, and a CI runner inside its network.

How a change reaches production:

1. A merge to the monorepo goes through a merge queue.
2. The release builds the image once and pins its digest in the GitOps repository's staging folder. Argo CD in staging deploys it.
3. A person promotes it to production with a change ticket. The freeze calendar is checked, and a change approver who is not the requester approves.
4. Argo CD in production deploys the same digest.

Infrastructure follows the same rules. Staging applies on merge. Production is applied by a manual workflow, with a ticket and an approver. Every night, drift between the code and the accounts is reported in a GitHub issue.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/devops/enterprise/README.md) and the [infrastructure README](./README.md) explain each piece, its threats and its trade-offs. This page gives the order to do things in, the command or console screen that gives every value, and how to check each step. The stack's "One-time setup" (§6 of its README) is the reference. This page expands it, from three empty repositories to the first promotion.

**Time and cost.** A full day the first time, including about 20 minutes per cluster and time spent on organisation-level settings. The running cost is that of two production-grade private clusters, in three accounts:

- EKS control planes, and the nodes Auto Mode starts;
- NAT gateways (one in staging, three in production);
- the Argo CD capability, which EKS bills by the hour;
- interface VPC endpoints;
- CodeBuild minutes for the runner;
- log storage, kept for one year.

Estimate your region in the [AWS Pricing Calculator](https://calculator.aws/) before you start. Section 13 removes everything.

**Who does what.** This tier assumes an organisation with separate duties. The setup needs these roles; one person can hold several, but production changes always need two people.

| Role | Needed for | Rights |
|---|---|---|
| AWS organisation administrator | §4, §7, §13 | The management account, and `OrganizationAccountAccessRole` (or your equivalent) in the three member accounts |
| Identity Center administrator | §4.3 | Create groups and read the instance |
| GitHub organisation owner | §2, §5, §9 | Create repositories and teams, register and install GitHub Apps |
| Platform team, security team | §6 onward | Code owners of the infrastructure repository (`.github/CODEOWNERS`) |
| Change approvers | §10.2, §11.3 | A GitHub team: they approve production applies and promotions |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `aws`, `gh`, `terraform`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| AWS (Amazon Web Services), IAM (identity and access management) | Amazon's cloud, and its permissions: which identity may do what, on which resource. |
| IAM role, ARN (Amazon Resource Name) | An identity that a person or a workflow takes on for an hour; the full name of any AWS resource. |
| SSO (single sign-on), STS (Security Token Service) | People sign in through IAM Identity Center's SSO; STS issues the one-hour credentials. |
| OIDC (OpenID Connect) | GitHub gives each run a short-lived OIDC token naming its repository, branch and environment. AWS accepts that token instead of a key. |
| Hub role | A role in the shared-services account that GitHub signs in to. It can only switch to the matching Terraform role in one other account. |
| EKS (Elastic Kubernetes Service), ECR (Elastic Container Registry) | AWS's managed Kubernetes, and its image registry. |
| VPC (virtual private cloud), NAT (network address translation) | Each environment's private network, and the gateway its nodes use to reach the internet. |
| KMS (Key Management Service) | AWS's encryption keys. Here they encrypt state, Kubernetes Secrets and logs. |
| Argo CD, GitOps | Argo CD keeps a cluster equal to what a Git repository says. GitOps is this way of deploying: CI writes to Git, the cluster pulls. |
| CodeConnections, CodeBuild | An AWS connection to GitHub, approved once per account, through which Argo CD and the runner read Git without a stored token. CodeBuild runs the in-network GitHub Actions runner. |
| GitHub App, client ID, private key | An identity registered on GitHub, with permissions you choose, installed on chosen repositories. A workflow signs with its private key (a `.pem` file) and gets a one-hour token. The client ID names the App. |
| Repository variable, secret, environment | `vars.NAME` (plain) and `secrets.NAME` (encrypted) in workflows. A GitHub environment is a named gate with its own rules, variables and secrets. |
| Ruleset, merge queue, CODEOWNERS | Rules on `main`; a queue that tests each merge on top of the others before it lands; the file naming who must approve changes to which paths. |
| Terraform state, root, bootstrap | Terraform's record of what it manages, kept in S3 (Simple Storage Service), one bucket per account; a folder planned and applied as one unit; the root an administrator applies by hand. |
| Conftest | Checks each Terraform plan against written rules (`policy/`). |
| UTC (Coordinated Universal Time) | The time zone of the freeze calendars. |
| ITSM (IT service management) | Your change-ticket system. The workflows check the ticket's format; a lookup in your ITSM is yours to add. |
| JSON (JavaScript object notation) | The text format of `gh api` and of several variables, read here with `jq`. |

---

## 1. Before you start

**Accounts.**

- A GitHub **organisation**, with three teams: `platform-team`, `security-team` and `change-approvers`.
- An AWS **organisation**, with IAM Identity Center enabled in your region.

**GitHub plan: GitHub Enterprise Cloud.** The repositories are **private** (§2) and use required reviewers on `production`, code owners, rulesets and a merge queue. In a private repository, required reviewers and the merge queue are offered only by GitHub Enterprise Cloud. A GitHub Free or Team organisation can follow this tutorial only with public repositories. Public repositories show the code to anyone. The GitHub App keys stay encrypted environment secrets: GitHub passes no secret to a workflow started from a fork, and these environments accept `main` only. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans), [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) and [merge queues](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue).

**Tools**, on your machine. Run each line's check:

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| AWS CLI | version 2 | [AWS CLI install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | `aws --version` |
| Terraform | 1.17.x (the workflows pin 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |
| Node.js | 26 (only to run the service's checks locally) | [nodejs.org](https://nodejs.org/) | `node --version` |

---

## 2. Create the three repositories

Create them private, with **GitHub Actions turned off** until §10. A push before the settings exist would start runs that fail.

```bash
gh auth login
ORG=my-org
gh repo create "$ORG/platform-infra"       --private --add-readme
gh repo create "$ORG/platform-deployments" --private --add-readme
gh repo create "$ORG/product"              --private --add-readme
for r in platform-infra platform-deployments product; do
  gh api -X PUT "repos/$ORG/$r/actions/permissions" -F enabled=false
  gh api -X PATCH "repos/$ORG/$r" -F allow_forking=false
done
```

Forking is turned off because the stack's README names it as a control: pull-request jobs can ask for the in-network runner (README §4, "Residual risks").

---

## 3. Collect your values

Write them once, outside the repositories, and load the file in every terminal you use for this tutorial:

```bash
cat > ~/devops-enterprise.env <<'EOF'
export ORG="my-org"
export INFRA_REPO="$ORG/platform-infra"
export GITOPS_REPO="$ORG/platform-deployments"
export APP_REPO="$ORG/product"
export REGION="ca-central-1"
export SHARED_ID="111111111111"        # aws organizations list-accounts
export STAGING_ID="222222222222"
export PRODUCTION_ID="333333333333"
export AWS_PROFILE="management"        # §4.1
EOF
source ~/devops-enterprise.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| Account IDs | The three member accounts | `aws organizations list-accounts --query 'Accounts[].[Name,Id]' --output table`, from the management account | Bootstrap input `accounts`; variable `ACCOUNTS` |
| `REGION` | Where everything regional lives | Your choice; Identity Center and the EKS capabilities must be available there | Bootstrap input `region`; variable `AWS_REGION` |
| State buckets | One per account | Named in §4.2 | Bootstrap input `state_buckets`; part of `TF_TARGETS` |
| Repository numeric IDs | What AWS trusts; a repository name can be registered again by someone else, its ID cannot be reused | `gh api "repos/$INFRA_REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'`, and the same for the two others | Bootstrap inputs `infra_repository`, `app_repository` and `gitops_repository`; variables `INFRA_REPOSITORY`, `APP_REPOSITORY` and `GITOPS_REPOSITORY` |
| Change approvers | Who approves production | `gh api "orgs/$ORG/teams/change-approvers" --jq .id` | Bootstrap input `change_approvers`; variable `CHANGE_APPROVERS` |
| Identity Center instance and groups | Argo CD's sign-in and roles | §4.3 | `envs/<env>/platform/terraform.tfvars` |
| Break-glass role | The incident role allowed to administer production's cluster | §4.3 | `envs/production/platform/terraform.tfvars` |
| Three GitHub Apps | Terraform's GitHub access (two Apps), and the pipeline's access to the GitOps repository | §5 | Variables, secrets and `shared/github/terraform.tfvars` (§5, §9) |

Everything else is **created** by Terraform, and Terraform writes it into GitHub itself: hub roles, registry address, cluster names, `TF_TARGETS`.

---

## 4. Prepare AWS

### 4.1 Sign in to the management account

```bash
aws configure sso --profile management   # once: start URL, region, management account, an administrator permission set
aws sso login --profile management
aws sts get-caller-identity              # Check: the management account's ID
```

The bootstrap reaches each member account by assuming `OrganizationAccountAccessRole`, which AWS Organizations creates in accounts it creates. For an account that was invited instead, create an equivalent role and pass its name as `-var=admin_role_name=…` in §7.

### 4.2 One state bucket per account

Each account keeps its own state. For each of the three, assume the admin role and create the bucket:

```bash
for ACCOUNT in "$SHARED_ID" "$STAGING_ID" "$PRODUCTION_ID"; do
  CREDS=$(aws sts assume-role --role-arn "arn:aws:iam::${ACCOUNT}:role/OrganizationAccountAccessRole" \
            --role-session-name tfstate-setup --query Credentials --output json)
  (
    export AWS_ACCESS_KEY_ID=$(jq -r .AccessKeyId <<<"$CREDS")
    export AWS_SECRET_ACCESS_KEY=$(jq -r .SecretAccessKey <<<"$CREDS")
    export AWS_SESSION_TOKEN=$(jq -r .SessionToken <<<"$CREDS")
    BUCKET="tfstate-${ACCOUNT}-${REGION}"
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
      --create-bucket-configuration LocationConstraint="$REGION"
    aws s3api put-public-access-block --bucket "$BUCKET" \
      --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
  )
done
```

The parentheses keep the borrowed credentials inside the loop; they expire within an hour. In `us-east-1`, leave out `--create-bucket-configuration`. The bootstrap adopts the buckets and turns on versioning, encryption and deletion protection.

**Check:**

```bash
aws s3api head-bucket --bucket "tfstate-${SHARED_ID}-${REGION}"
```

From the shared account's role, this returns without an error, and the same is true for the two other buckets.

### 4.3 Identity Center: the values for `terraform.tfvars`

Argo CD signs people in through Identity Center. Create, or choose, two groups: one for Argo CD administrators (for example `platform-team`) and one for viewers (for example `engineering`). Then read the values:

```bash
aws sso-admin list-instances --query 'Instances[0].[InstanceArn,IdentityStoreId]' --output text
```

```bash
aws identitystore list-groups --identity-store-id d-XXXXXXXXXX \
  --filters AttributePath=DisplayName,AttributeValue=platform-team --query 'Groups[0].GroupId' --output text
```

Run the second command again with your viewers' group name.

**The break-glass role** is the role that an incident permission set (for example `PlatformIncident`) creates in the production account. Find its ARN in IAM, in the production account, under the path `/aws-reserved/sso.amazonaws.com/`. If you have no such permission set yet, use an empty list (`[]`) for now. Then nobody but Terraform administers the production cluster.

---

## 5. Register the three GitHub Apps

All three: *your organisation's Settings → Developer settings → GitHub Apps → New GitHub App*. For each, clear **Webhook → Active** (they only sign in), choose **Where can this GitHub App be installed? → Only on this account**, and set the permissions below. After creating each one:

- note its **Client ID** (on *General*; it starts with `Iv`, and it is not the App ID);
- under *Private keys*, choose **Generate a private key**. This downloads a `.pem` file, and GitHub keeps no copy of it;
- under *Install App*, choose your organisation, then **Only select repositories**.

| App | Repository permissions | Install on | Used by |
|---|---|---|---|
| `infra-reader` | Administration, Environments, Variables: **Read-only** | `product`, `platform-deployments` | Infrastructure plans, on pull requests and every night |
| `infra-writer` | Administration, Environments, Variables: **Read and write** | `product`, `platform-deployments` | Infrastructure applies of `shared/github` |
| `gitops-writer` | Contents: **Read and write** | `platform-deployments` only | The pipeline: `release.yml` and `promote.yml` commit digests |

**Why two Apps for Terraform.** A pull request can edit the workflow, so the key that a pull-request job can reach must be unable to write. The writing key lives on the `infra-shared` environment, which accepts `main` only.

**The GitOps App's ID**, which the GitOps ruleset uses to let that App push, and nobody else:

```bash
gh api apps/my-org-gitops-writer --jq '{client_id: .client_id, app_id: .id}'
```

Keep the three `.pem` files until §9, then delete them.

**Keyless option, in preview.** GitHub is previewing a way for an App owned by an organisation and installable "Only on this account" to sign in from Actions with the run's OIDC token, with no private key. It needs a federation policy created by an organisation owner. `actions/create-github-app-token` uses it when no private key is given. These examples keep keys until that feature is generally available. Then the three secrets of §9 are what you remove.

---

## 6. Fill the infrastructure and GitOps repositories, then push

**6.1 Copy the code.** Clone this portfolio next to your repositories (read-only), then copy:

```bash
gh repo clone "$INFRA_REPO" && gh repo clone "$GITOPS_REPO"
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git portfolio
P=portfolio/catalog
cp -R "$P/infrastructure/devops/enterprise/." platform-infra/
rm platform-infra/catalog.yaml platform-infra/TUTORIAL.md
cp -R "$P/pipelines/devops/enterprise/gitops-repo/apps" platform-deployments/
```

The GitOps repository gets `apps/` only. Its `argocd/applicationset.yaml` is an illustration: Terraform applies the real ApplicationSet in each cluster (§10).

**6.2 Replace every example value.** The apply job refuses to start while one is left:

```bash
cd platform-infra
grep -rn '# EXAMPLE' --include='*.tf' --include='*.tfvars' .
grep -n '@ORG/' .github/CODEOWNERS
```

| File | What to put |
|---|---|
| `.github/CODEOWNERS` | Replace `@ORG` with `@my-org`. Keep, or rename, the three teams |
| `shared/github/terraform.tfvars` | `gitops_app`: the `client_id` and `app_id` of `gitops-writer` (§5) |
| `envs/staging/platform/terraform.tfvars`, `envs/production/platform/terraform.tfvars` | `identity_center`: `instance_arn` and `region` (§4.3); in `argocd_rbac`, the two group IDs; in production, `break_glass_role_arns` |
| `change-freezes.tsv` | Your production freeze calendar, in UTC. The example contains a year-end freeze: while it lasts, `production.yml` refuses every non-emergency run |

Delete each `# EXAMPLE` comment once its value is yours. Then run both `grep` commands again: they must print nothing.

**6.3 Push both repositories**, before the bootstrap and `shared/github` turn on rulesets that accept changes through pull requests only:

```bash
git add -A && git commit -m "Platform infrastructure" && git push origin HEAD:main
cd ../platform-deployments
git add -A && git commit -m "GitOps layout: apps/web" && git push origin HEAD:main
cd ..
```

The overlays in `apps/web/overlays/*/kustomization.yaml` hold a placeholder image, with digest `sha256:000…`. Argo CD reports `web` as *Degraded* until the first release (§11) replaces it. Only CI writes that field.

---

## 7. Apply the bootstrap

The bootstrap sets up, in each account:

- a baseline: the state bucket's settings and key, the permissions boundary, and `terraform-plan` and `terraform-apply`;
- in shared services, the GitHub OIDC provider and the hub roles;
- in staging and production, a pending GitHub connection;
- on the infrastructure repository, its environments, its variables and its ruleset.

An administrator applies it from the management account. No workflow can change it.

```bash
cd platform-infra/bootstrap
cat > bootstrap.s3.tfbackend <<EOF
bucket      = "tfstate-${SHARED_ID}-${REGION}"
region      = "${REGION}"
assume_role = { role_arn = "arn:aws:iam::${SHARED_ID}:role/OrganizationAccountAccessRole" }
EOF
export GITHUB_TOKEN="$(gh auth token)"   # an owner, or an admin of the infrastructure repository
terraform init -backend-config=bootstrap.s3.tfbackend
```

```bash
repo() { gh api "repos/$1" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'; }
terraform apply \
  -var="region=${REGION}" \
  -var="accounts={\"shared\":\"${SHARED_ID}\",\"staging\":\"${STAGING_ID}\",\"production\":\"${PRODUCTION_ID}\"}" \
  -var="state_buckets={\"shared\":\"tfstate-${SHARED_ID}-${REGION}\",\"staging\":\"tfstate-${STAGING_ID}-${REGION}\",\"production\":\"tfstate-${PRODUCTION_ID}-${REGION}\"}" \
  -var="infra_repository=$(repo "$INFRA_REPO")" \
  -var="app_repository=$(repo "$APP_REPO")" \
  -var="gitops_repository=$(repo "$GITOPS_REPO")" \
  -var="change_approvers={\"teams\": [$(gh api "orgs/$ORG/teams/change-approvers" --jq .id)]}"
cd ../..
```

`bootstrap.s3.tfbackend` is ignored by Git (`.gitignore`). It holds no secret, only where the state is.

**Check:**

```bash
gh variable list --repo "$INFRA_REPO"
```

It lists `ACCOUNTS`, `APP_REPOSITORY`, `AWS_REGION`, `CHANGE_APPROVERS`, `GITOPS_REPOSITORY`, `HUB_PLAN_ROLE_ARN`, `INFRA_REPOSITORY`, `OIDC_SUBJECT_FORMAT` and `TF_TARGETS`. Each of `infra-shared`, `infra-staging` and `infra-production` has a `HUB_APPLY_ROLE_ARN`.

`unset GITHUB_TOKEN` afterwards.

---

## 8. Approve the GitHub connections (once per workload account)

Argo CD and the runner read Git through an AWS connection, not a token. The bootstrap created one, named `github` and *Pending*, in staging and in production. Approving it is a console handshake, so no command can do it for you:

1. Sign in to the **staging** account's console (Identity Center, an administrator permission set).
2. Open *Developer Tools → Settings → Connections*, choose `github`, then **Update pending connection**.
3. Install the **AWS Connector for GitHub** App on your organisation (or reuse the installation). Give it **`platform-infra` and `platform-deployments` only**.
4. The status becomes **Available**.

Do the same in the **production** account. Until both are *Available*, the platform roots stop at a check that says so.

---

## 9. Hand GitHub the App credentials

**9.1 The infrastructure repository**: the two client IDs as variables, the reader's key at repository level, and the writer's key on `infra-shared` only (the one scope whose apply writes to GitHub):

```bash
gh variable set GH_PLAN_APP_CLIENT_ID  --body "Iv23li…reader" --repo "$INFRA_REPO"
gh variable set GH_APPLY_APP_CLIENT_ID --body "Iv23li…writer" --repo "$INFRA_REPO"
gh secret set GH_PLAN_APP_KEY                    --repo "$INFRA_REPO" < ~/Downloads/my-org-infra-reader.*.private-key.pem
gh secret set GH_APPLY_APP_KEY --env infra-shared --repo "$INFRA_REPO" < ~/Downloads/my-org-infra-writer.*.private-key.pem
```

**9.2 The monorepo** needs `GITOPS_APP_PRIVATE_KEY` on its `staging` and `production` environments. Those environments are created by `shared/github` in §10.1, so this is the last step of §10.1.

`gh secret set` stores the whole file, `BEGIN` and `END` lines included, which is what the token step expects.

**Check:**

```bash
gh secret list --repo "$INFRA_REPO"
gh secret list --env infra-shared --repo "$INFRA_REPO"
```

---

## 10. First applies: shared and staging, then production

Turn Actions on in the infrastructure repository:

```bash
gh api -X PUT "repos/$INFRA_REPO/actions/permissions" -F enabled=true
```

### 10.1 Shared and staging

```bash
gh workflow run terraform.yml --repo "$INFRA_REPO" --ref main
```

*Actions → terraform* plans, checks each plan with Conftest, and applies, in this order:

1. `shared-registry`: one ECR repository per service in [`services.yaml`](./services.yaml), and the `build` role.
2. `shared-github`: on the monorepo, the variables, the `staging` and `production` environments, and the `main` ruleset with its merge queue. On the GitOps repository, the ruleset that only `gitops-writer` bypasses.
3. `staging-platform`: network, private cluster, Argo CD, and the CodeBuild runner. This takes about 20 minutes.
4. `staging-gitops`, **on the new runner inside the VPC**: the namespaces, the cluster registration, the AppProject and the ApplicationSet.

Then give the pipeline its GitOps key, now that the environments exist:

```bash
for env in staging production; do
  gh secret set GITOPS_APP_PRIVATE_KEY --env "$env" --repo "$APP_REPO" < ~/Downloads/my-org-gitops-writer.*.private-key.pem
done
```

Delete the three `.pem` files.

**Check:**

```bash
gh variable list --repo "$APP_REPO"
```

It lists `AWS_BUILD_ROLE_ARN`, `AWS_REGION`, `ECR_REGISTRY`, `GITOPS_APP_CLIENT_ID` and `GITOPS_REPOSITORY`.

### 10.2 Production, under change control

```bash
gh workflow run production.yml --repo "$INFRA_REPO" --ref main -f change-ticket=CHG0000001
```

Use your own ticket number: `CHG` followed by seven digits. The run:

1. checks the freeze calendar;
2. plans `production-platform` and waits for a **change approver** who is not you;
3. checks the calendar again, then applies;
4. does the same for `production-gitops`, on the production runner.

The ticket appears in each AWS session name, so CloudTrail records which change made which call.

**Check.** Both runs are green. In each workload account, `aws eks describe-cluster --name platform-staging --query cluster.status` (or `platform-production`) prints `"ACTIVE"`.

---

## 11. The first release

### 11.1 Fill the monorepo

```bash
gh repo clone "$APP_REPO" && cd product
git switch -c first-service
P=../portfolio/catalog
mkdir -p .github/workflows services/web
cp "$P"/pipelines/devops/enterprise/.github/workflows/*.yml .github/workflows/
cp "$P/pipelines/devops/enterprise/.github/dependabot.yml" .github/
cp -R "$P/pipelines/devops/enterprise/scripts" "$P/pipelines/devops/enterprise/deploy" .
cp -R "$P/starters/node-service/." services/web/
mv services/web/.nvmrc .     # one Node.js version for the whole monorepo
cp "$P/pipelines/devops/startup/Dockerfile" "$P/pipelines/devops/startup/.dockerignore" services/web/
```

What each piece is for:

- `services/web/` is the [starter service](../../../starters/node-service/README.md), which meets the [repository contract](../../../pipelines/devops/enterprise/README.md#5-repository-contract): `lint`, `typecheck`, `test`, a lock file, and a `Dockerfile`.
- The Dockerfile is the DevOps · Startup one: a distroless, non-root Node.js 26 image. This portfolio's CI builds the starter with it.
- The service's name, `web`, matches `services.yaml`, the ECR repository and the GitOps folder `apps/web/`.
- Keep `deploy/change-freezes.tsv` identical to the infrastructure repository's `change-freezes.tsv`: one freeze covers both.

### 11.2 Merge through the queue

```bash
gh api -X PUT "repos/$APP_REPO/actions/permissions" -F enabled=true
git add -A && git commit -m "Service web, delivery pipeline" && git push -u origin first-service
gh pr create --repo "$APP_REPO" --fill
```

`ci.yml` finds `web` affected, then lints, tests and builds it, and `ci-gate` reports. A reviewer approves, and you choose **Merge when ready**. The queue runs CI again on top of `main`, then merges.

`release.yml` then:

1. builds the image once, pushes `…/web:<sha>` and attests it;
2. in the `staging` environment, commits the digest into `apps/web/overlays/staging` of the GitOps repository with `gitops-writer`'s one-hour token.

Argo CD in staging syncs it within minutes.

**Check.** The GitOps repository has a new commit, *staging: …*, with `Source-Commit:` and `Pipeline-Run:` trailers.

The cluster API and Argo CD's interface are private: only a network path into the VPC reaches them. If you have one, Argo CD shows `web-staging` as *Synced* and *Healthy*. To keep the interface public, behind Identity Center, set `argocd_private_endpoint = false` in `envs/staging/platform/main.tf` through a pull request.

### 11.3 Promote to production

```bash
gh workflow run promote.yml --repo "$APP_REPO" --ref main -f service=web -f change-ticket=CHG0000002
```

A change approver approves the `promote` job. The run reads the digest that staging runs, and commits it to `apps/web/overlays/production`. Argo CD in production deploys it. **Rolling back** means reverting that commit in the GitOps repository.

---

## 12. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| Bootstrap: `AccessDenied` assuming `OrganizationAccountAccessRole` | The account was invited, not created by Organizations, so it has no such role | Create an admin role there, and pass `-var=admin_role_name=…` |
| Apply job: **No example values left** fails | A `# EXAMPLE` comment or `@ORG/` is left | §6.2, through a pull request |
| Platform root: the connection is not available | §8 not done in that account | Approve the connection; re-run |
| `staging-gitops` stays *Queued* | The runner never registered: the connection lacks the infrastructure repository, or the CodeBuild webhook is missing | The connection's repository access (§8); the webhook under the CodeBuild project in the console |
| Conftest fails a plan | A plan breaks a rule in `policy/` (public endpoint, missing boundary, deleting a protected type) | Read the message: it names the resource and the rule. Change the code, not the rule, unless the rule itself needs a reviewed change |
| `production.yml`: the change window is closed | A freeze in `change-freezes.tsv` | Wait, or run with `emergency: true` and an emergency ticket. Approval still applies |
| `production` waits indefinitely | Only you are in `change-approvers`, and self-review is prevented | Another approver approves. This is the control |
| `release.yml`: `gitops-staging` fails at the token step | `GITOPS_APP_PRIVATE_KEY` is missing on `staging`, or `gitops-writer` is not installed on the GitOps repository | §10.1, §5 |
| The push to the GitOps repository is refused | The ruleset's bypass actor is not your App: wrong `app_id` in `shared/github/terraform.tfvars` | Fix it through a pull request; `shared-github` re-applies |
| Argo CD: `web` *Degraded*, `ImagePullBackOff` | Before the first release, the placeholder digest; after it, cross-account pull permissions | The first release replaces it. Otherwise, see "Not validated" in the stack's README (§10) |

---

## 13. Tear it down

Production is protected twice: by `deletion_protection` on its cluster, and by the Conftest rule that refuses to delete protected types. In order:

1. **Remove what Argo CD deployed**: delete `apps/web/overlays/*` in the GitOps repository, through a pull request. Argo CD prunes it.
2. **Lift the protections**, in one pull request on the infrastructure repository:
   - set `deletion_protection = false` in `envs/production/platform/main.tf`;
   - remove the types you are deleting from `protected_types` in `policy/terraform.rego`.

   Merge it, then apply production with `production.yml` and a ticket.
3. **Destroy**, from your machine, as each account's administrator. Go in reverse order: `envs/production/platform`, `envs/staging/platform`, `shared/registry` (empty its ECR repositories first), `shared/github`. Each root reads its account and bucket from `TF_TARGETS`. The `gitops` roots need no destroy of their own: their objects live in the clusters.
4. **The bootstrap's protected resources** are left on purpose (`prevent_destroy`), and you delete them by hand in each account:
   - empty and delete the state bucket, every version included;
   - delete the `terraform-*` and `hub-*` roles, the `platform-boundary` policy and the OIDC provider;
   - schedule the KMS keys for deletion;
   - delete the `github` connections.
5. **GitHub.** Delete the three Apps, and uninstall the AWS Connector if nothing else uses it. Then delete the repositories you no longer need.
6. **Accounts.** To close the member accounts, see *AWS Organizations → Accounts → Close*.

---

## Appendix: every variable and secret

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `ACCOUNTS` | Variable, infrastructure repository | Bootstrap (§7) | The three account IDs, as JSON | `_root.yml`, every root's `TF_VAR_accounts` |
| `TF_TARGETS` | Variable, infrastructure repository | Bootstrap | Per scope: account, bucket, plan and apply roles (JSON) | `_root.yml`, which account and bucket a root uses |
| `HUB_PLAN_ROLE_ARN` | Variable, infrastructure repository | Bootstrap | `hub-plan` in shared services | `_root.yml`, plans |
| `HUB_APPLY_ROLE_ARN` | Variable, each `infra-*` environment | Bootstrap | `hub-apply-<scope>` | `_root.yml`, applies |
| `AWS_REGION` | Variable, infrastructure repository | Bootstrap | Your region | `_root.yml` |
| `OIDC_SUBJECT_FORMAT` | Variable, infrastructure repository | Bootstrap | `immutable` or `legacy` | `_root.yml` |
| `APP_REPOSITORY`, `GITOPS_REPOSITORY`, `INFRA_REPOSITORY` | Variables, infrastructure repository | Bootstrap | Each repository with its numeric IDs (JSON) | `_root.yml`, roots' inputs and App token scope |
| `CHANGE_APPROVERS` | Variable, infrastructure repository | Bootstrap | Team and user IDs (JSON) | `_root.yml`, `TF_VAR_change_approvers` |
| `GH_PLAN_APP_CLIENT_ID` | Variable, infrastructure repository | You (§9.1) | `infra-reader`'s client ID | `_root.yml`, plans and drift |
| `GH_APPLY_APP_CLIENT_ID` | Variable, infrastructure repository | You (§9.1) | `infra-writer`'s client ID | `_root.yml`, applies |
| `GH_PLAN_APP_KEY` | **Secret**, infrastructure repository | You (§9.1) | `infra-reader`'s private key | `terraform.yml`, `drift.yml`, `production.yml` → `_root.yml` |
| `GH_APPLY_APP_KEY` | **Secret**, `infra-shared` environment | You (§9.1) | `infra-writer`'s private key | `terraform.yml` → `_root.yml`, `shared-github` apply |
| `AWS_REGION` | Variable, monorepo | `shared/github` (§10.1) | Your region | `release.yml` |
| `AWS_BUILD_ROLE_ARN` | Variable, monorepo | `shared/github` | The `build` role in shared services | `release.yml`, push to ECR |
| `ECR_REGISTRY` | Variable, monorepo | `shared/github` | `<shared>.dkr.ecr.<region>.amazonaws.com` | `release.yml` |
| `GITOPS_REPOSITORY` | Variable, monorepo | `shared/github` | The GitOps repository's name | `release.yml`, `promote.yml` |
| `GITOPS_APP_CLIENT_ID` | Variable, monorepo | `shared/github`, from your `terraform.tfvars` | `gitops-writer`'s client ID | `release.yml`, `promote.yml` |
| `GITOPS_APP_PRIVATE_KEY` | **Secret**, monorepo's `staging` and `production` environments | You (§10.1) | `gitops-writer`'s private key | `release.yml` (staging), `promote.yml` (production) |
| `gitops_app` | Terraform setting, `shared/github/terraform.tfvars` | You (§6.2) | `client_id`, `app_id` | The GitOps ruleset's bypass actor |
| `identity_center`, `argocd_rbac`, `break_glass_role_arns` | Terraform settings, `envs/<env>/platform/terraform.tfvars` | You (§6.2) | Identity Center instance, group IDs, incident role | Argo CD's sign-in and roles; cluster admin access |
| `GITHUB_TOKEN` | Your shell only, §7 | You | `gh auth token` | The bootstrap's GitHub provider. Never stored |
