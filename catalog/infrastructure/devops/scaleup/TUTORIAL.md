# Tutorial · DevOps · Scale-up: two repositories, two EKS environments, and the gates between them

**What you will have at the end.** Two GitHub repositories:

- an **application repository**, with a small web service, its Helm chart and the pipeline;
- an **infrastructure repository**, with the Terraform code and its own workflow.

From them, in one AWS account:

- a staging cluster and a production cluster;
- an image registry;
- the roles each workflow signs in as.

How changes reach production:

- A merge to the application's `main` builds one image, deploys it to staging, tests it there, then waits for a reviewer before deploying the same image to production.
- A merge to the infrastructure's `main` applies the shared resources, then staging, then production, again behind a reviewer.
- No AWS key and no GitHub token is stored in either repository. The only stored secrets are two GitHub App private keys, and §7 explains why they cannot be avoided today.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/devops/scaleup/README.md) and the [infrastructure README](./README.md) explain each piece and why it is there. This page gives:

- the order to do things in;
- the command that produces every value;
- how to check each step.

Where the pipeline README's "One-time setup" lists AWS and GitHub settings to create by hand, follow this page instead: Terraform creates all of them.

**Time and cost.** About three hours the first time, most of it waiting for the clusters (about 15 minutes each). This is not a free-tier setup. At AWS's published prices, the fixed costs are:

- two EKS control planes, at 10 cents (in United States dollars) an hour each;
- four NAT gateways (one in staging, three in production), each billed by the hour and by the gigabyte;
- the nodes EKS Auto Mode starts for your pods.

Expect a few hundred dollars a month while it runs. Check your region in the [AWS Pricing Calculator](https://calculator.aws/). Section 11 removes everything.

**Who does what.** This tier assumes a team. Both repositories require a reviewer who is not the author, for every merge and for every production change. One person can do the setup, but cannot get a change to production alone.

| Role | Needed for | Rights |
|---|---|---|
| AWS administrator | §4–§6, §11 | `AdministratorAccess` in the account (the bootstrap creates IAM roles and a permissions boundary) |
| GitHub administrator | §2, §6, §7 | **Admin** on both repositories, and the right to register GitHub Apps for the owner (an organisation owner, or a member allowed to manage Apps) |
| Reviewer | §8 onward | A second person, write access to both repositories, listed in `production_reviewers` |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `aws`, `gh`, `terraform`, `kubectl`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| AWS (Amazon Web Services), IAM (identity and access management) | Amazon's cloud, and its permissions: which identity may do what, on which resource. |
| IAM role, ARN (Amazon Resource Name) | A role is an AWS identity that a person or a workflow takes on for a short time. An ARN is the full name of any AWS resource, such as `arn:aws:iam::123456789012:role/terraform/terraform-plan`. |
| SSO (single sign-on), STS (Security Token Service) | You sign in to the AWS CLI through IAM Identity Center's SSO. STS issues the one-hour credentials that both you and the workflows use. |
| OIDC (OpenID Connect) | GitHub gives each run a short-lived OIDC token that says which repository, branch and environment it comes from. AWS accepts that token instead of a key. |
| EKS (Elastic Kubernetes Service), ECR (Elastic Container Registry) | AWS's managed Kubernetes, and its image registry. |
| VPC (virtual private cloud), NAT (network address translation) gateway | The private network each cluster runs in, and the gateway that lets its nodes reach the internet without being reachable from it. |
| KMS (Key Management Service) | AWS's encryption keys. Here they encrypt the Terraform state, the cluster's Kubernetes secrets and the network flow logs. |
| GitHub App, client ID, private key | An identity that you register on GitHub, with permissions you choose, installed on chosen repositories. A workflow proves it is the App by signing with the App's private key (a `.pem` file), and gets back a one-hour token. The client ID names the App. |
| Repository variable, secret, environment | Non-secret settings are read as `vars.NAME`, and encrypted ones as `secrets.NAME`. A GitHub environment (here `staging`, `production`, `infra-global`, `infra-staging` and `infra-production`) is a named gate with its own rules (branch, reviewers), variables and secrets. |
| Ruleset | GitHub's rules on a branch: here, `main` accepts only reviewed pull requests whose required check passed. |
| Terraform state, root, bootstrap | State is Terraform's record of what it manages, kept in an S3 (Simple Storage Service) bucket. A root is a folder that Terraform plans and applies as one unit. The bootstrap is the root an administrator applies by hand. |
| JSON (JavaScript object notation) | The text format of `gh api` and `terraform output -json`, read here with `jq`. |

---

## 1. Before you start

**Accounts.**

- A GitHub **organisation**. A personal account also works, with public repositories (see **GitHub plan** below); it has no teams, so list your reviewers as users.
- An AWS account where you can sign in as an administrator, ideally through IAM Identity Center.

**GitHub plan.** §2 creates **private** repositories, and the bootstrap gives the `production` environments **required reviewers**. In a private repository, required reviewers are offered only by GitHub Enterprise Cloud; on GitHub Free, Pro and Team they work in public repositories only. The other settings the bootstrap writes (environments with their branch rules, the `main` ruleset) need GitHub Team or Enterprise Cloud in a private repository. So run it either with GitHub Enterprise Cloud and private repositories, or on any organisation plan, GitHub Free included, with public repositories (`--public` instead of `--private`). Public repositories show the code to anyone. The GitHub App keys stay encrypted environment secrets: GitHub passes no secret to a workflow started from a fork, and these environments accept `main` only. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

**Tools**, on your machine. Run each line's check:

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| AWS CLI | version 2 | [AWS CLI install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | `aws --version` |
| Terraform | 1.17.x (the workflow pins 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |
| Node.js | 26 (only to run the service's checks locally, §8) | [nodejs.org](https://nodejs.org/) | `node --version` |

---

## 2. Create the two repositories and put the code in them

**2.1 Create two private repositories**, with **GitHub Actions turned off** for now. The workflows need settings that do not exist yet, and every push before then would start a run that fails. Replace `my-org` with your organisation:

```bash
gh auth login
gh repo create my-org/my-service       --private --add-readme
gh repo create my-org/my-service-infra --private --clone
for r in my-org/my-service my-org/my-service-infra; do
  gh api -X PUT "repos/$r/actions/permissions" -F enabled=false
done
```

The application repository gets only a README for now. Its code arrives as a pull request in §8, so that you watch every gate work the first time.

**2.2 Fill the infrastructure repository.** Clone this portfolio next to it (read-only; nothing is pushed there), then copy the whole stack:

```bash
cd my-service-infra
git branch -M main
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
P=../portfolio/catalog
cp -R "$P/infrastructure/devops/scaleup/." .
rm catalog.yaml TUTORIAL.md   # portfolio metadata; keep README.md as your documentation
```

**2.3 Replace the example values.** Two lines end in `# EXAMPLE`; the apply job refuses to start until none are left:

```bash
grep -rn '# EXAMPLE' --include='*.tf' .
```

| File | Line | What to put |
|---|---|---|
| `envs/staging/platform/main.tf` | `app_url = "https://staging.app.example.com"` | The address you will give the service in staging |
| `envs/production/platform/main.tf` | `app_url = "https://app.example.com"` | The address in production |

Remove the `# EXAMPLE` comment from each line. `APP_URL` is the link GitHub shows on each deployment. Nothing calls it: the chart exposes the service inside the cluster only (a `ClusterIP` Service), and the smoke test runs from inside the cluster. Publishing the service on that address, with an ingress or a load balancer, is your own next step.

**2.4 Push it**, before the bootstrap. The bootstrap turns on a ruleset that, from then on, accepts changes to `main` only through reviewed pull requests:

```bash
git add -A
git commit -m "Infrastructure: bootstrap, global, staging, production"
git push -u origin main
```

---

## 3. Collect your values

Write them once, in a file outside both repositories, and load it in every terminal you use for this tutorial:

```bash
cat > ~/devops-scaleup.env <<'EOF'
# AWS
export AWS_PROFILE="admin"                         # the CLI profile from §4
export REGION="ca-central-1"                       # every regional resource; the stack's default
# GitHub
export APP_REPO="my-org/my-service"
export INFRA_REPO="my-org/my-service-infra"
export REVIEWERS_TEAM="platform-reviewers"         # a team of the organisation (or use users, below)
EOF
source ~/devops-scaleup.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| `AWS_PROFILE` | Your administrator sign-in | `aws configure sso` (§4) | Your terminal only |
| `REGION` | Where everything is created | `aws ec2 describe-regions --query 'Regions[].RegionName'` | Bootstrap input `region`; it becomes the variable `AWS_REGION` |
| Account ID | Part of the bucket name and of every ARN | `aws sts get-caller-identity --query Account --output text` | The bucket name (§5) |
| `BUCKET` | Where Terraform keeps its state | Computed in §5 | Bootstrap input `state_bucket`; variable `TF_STATE_BUCKET` |
| Repository numeric IDs | What AWS trusts. A name can be registered again by someone else; an ID cannot be reused | `gh api "repos/$APP_REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'`, and the same for `$INFRA_REPO` | Bootstrap inputs `app_repository` and `infra_repository`; variable `APP_REPOSITORY` |
| Reviewer IDs | Who approves production | Team: `gh api "orgs/${APP_REPO%%/*}/teams/$REVIEWERS_TEAM" --jq .id`. User: `gh api users/NAME --jq .id` | Bootstrap input `production_reviewers`; variable `PRODUCTION_REVIEWERS` |
| Subject format | How GitHub's OIDC token names a repository | `immutable` for repositories created after 2026-07-15 (yours); `legacy` only for older ones that have not opted in | Bootstrap input `subject_format` (default `immutable`); variable `OIDC_SUBJECT_FORMAT` |
| Two GitHub Apps | Terraform's access to the application repository's settings | Registered in §7 | Variables `GH_PLAN_APP_CLIENT_ID` and `GH_APPLY_APP_CLIENT_ID`; secrets `GH_PLAN_APP_KEY` and `GH_APPLY_APP_KEY` |

Everything else, such as the role names, the registry address and the cluster names, is **created** by Terraform. Terraform also writes it into GitHub, so you never type it.

---

## 4. Sign in to AWS

Configure a profile once, through IAM Identity Center. The wizard asks for your start URL and region, then the account and the permission set (an administrator one):

```bash
aws configure sso --profile admin
```

On the following days:

```bash
aws sso login --profile admin
```

**Check:**

```bash
aws sts get-caller-identity
```

It prints your account ID and an `assumed-role/AWSReservedSSO_AdministratorAccess…` ARN. Without IAM Identity Center, any administrator credentials the CLI can use will work, provided they are not long-lived access keys saved on disk.

---

## 5. Create the state bucket

The one resource Terraform cannot create for itself is the place where it stores its state:

```bash
export BUCKET="tfstate-$(aws sts get-caller-identity --query Account --output text)-${REGION}"
echo "export BUCKET=\"$BUCKET\"" >> ~/devops-scaleup.env
aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
  --create-bucket-configuration LocationConstraint="$REGION"
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

In `us-east-1`, leave out `--create-bucket-configuration`; that region refuses it.

**Check:**

```bash
aws s3api head-bucket --bucket "$BUCKET"
```

It returns without an error. The bootstrap adopts the bucket on its first apply, then turns on versioning, KMS encryption and deletion protection ([`bootstrap/state.tf`](./bootstrap/state.tf)).

---

## 6. Apply the bootstrap

The bootstrap creates:

- the trust between GitHub and AWS (the OIDC provider);
- the permissions boundary that caps every role Terraform creates later;
- Terraform's four roles: `terraform-plan`, which only reads, and `terraform-apply-global`, `-staging` and `-production`, each limited to its own resources;
- on the infrastructure repository: the variables, the three `infra-*` environments and the `main` ruleset.

You apply it from your machine. No workflow may change its own permissions.

```bash
export GITHUB_TOKEN="$(gh auth token)"   # your own token: you are admin of both repositories
terraform -chdir=bootstrap init -backend-config="bucket=${BUCKET}" -backend-config="region=${REGION}"
```

```bash
terraform -chdir=bootstrap apply \
  -var="state_bucket=${BUCKET}" -var="region=${REGION}" \
  -var="infra_repository=$(gh api "repos/${INFRA_REPO}" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')" \
  -var="app_repository=$(gh api "repos/${APP_REPO}" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')" \
  -var="production_reviewers={\"teams\": [$(gh api "orgs/${APP_REPO%%/*}/teams/${REVIEWERS_TEAM}" --jq .id)]}"
```

To list people instead of a team: `-var='production_reviewers={"users": [12345, 67890]}'`, using the IDs from §3. Read the plan, then type `yes`.

**Check:**

```bash
gh variable list --repo "$INFRA_REPO"
```

It lists `APP_REPOSITORY`, `AWS_REGION`, `OIDC_SUBJECT_FORMAT`, `PRODUCTION_REVIEWERS`, `TF_PLAN_ROLE_ARN` and `TF_STATE_BUCKET`. Each `infra-*` environment, under *Settings → Environments*, has its own `TF_APPLY_ROLE_ARN`.

`unset GITHUB_TOKEN` when you are done: from here on, no step needs your token.

---

## 7. Register the two GitHub Apps

**Why Apps, and why two.** Terraform manages the application repository's settings: its environments, reviewers, variables and ruleset. The workflow's own token (`GITHUB_TOKEN`) cannot do this, because it reaches only the repository it runs in. A GitHub App can, and the token it gets lasts one hour.

There are two Apps because a pull request can edit the workflow. A pull request could therefore use any key its jobs can reach, so that key must be read-only:

- `infra-reader` serves pull-request plans;
- `infra-writer` serves applies only. Its key lives on the `infra-*` environments, which accept only `main`.

**7.1 Register each App.** On GitHub: your organisation's *Settings → Developer settings → GitHub Apps → New GitHub App*. Fill in:

| Field | `infra-reader` | `infra-writer` |
|---|---|---|
| GitHub App name | Unique on GitHub, e.g. `my-org-infra-reader` | e.g. `my-org-infra-writer` |
| Homepage URL | Your infrastructure repository's URL | The same |
| Webhook | Clear **Active**: the App only signs in, it receives no events | The same |
| Repository permissions | **Administration**: Read-only · **Environments**: Read-only · **Variables**: Read-only (Metadata becomes Read-only by itself) | **Administration**: Read and write · **Environments**: Read and write · **Variables**: Read and write |
| Where can this GitHub App be installed? | **Only on this account** | The same |

Then **Create GitHub App**.

**7.2 Note the client ID and create a private key.**

- On the App's page, *General* shows the **Client ID** (it starts with `Iv`). It is not the App ID: the workflow uses the client ID.
- Lower on the same page, *Private keys → Generate a private key* downloads a `.pem` file. GitHub keeps only the public half, so this download is the only copy.

**7.3 Install each App on the application repository only.** On the App's page, open *Install App*, choose your organisation, then **Only select repositories** → `my-service`. The infrastructure repository does not need either App: it reads and writes only its own state, in AWS.

**7.4 Hand them to the infrastructure repository.** The variables and the reader's key go at repository level. The writer's key goes on each `infra-*` environment only:

```bash
gh variable set GH_PLAN_APP_CLIENT_ID  --body "Iv23li…reader" --repo "$INFRA_REPO"
gh variable set GH_APPLY_APP_CLIENT_ID --body "Iv23li…writer" --repo "$INFRA_REPO"
gh secret set GH_PLAN_APP_KEY --repo "$INFRA_REPO" < ~/Downloads/my-org-infra-reader.*.private-key.pem
for env in infra-global infra-staging infra-production; do
  gh secret set GH_APPLY_APP_KEY --env "$env" --repo "$INFRA_REPO" < ~/Downloads/my-org-infra-writer.*.private-key.pem
done
```

`gh secret set` reads the whole file, `BEGIN` and `END` lines included, which is the form the workflow's token step expects.

**Check:**

```bash
gh secret list --repo "$INFRA_REPO"
gh secret list --env infra-production --repo "$INFRA_REPO"
```

The first lists `GH_PLAN_APP_KEY`; the second, `GH_APPLY_APP_KEY`.

Then **delete both `.pem` files** from your machine. If a key is ever lost or leaked, generate a new one on the App's page, set the secret again, and delete the old key there.

**Keyless option, preview.** GitHub is previewing a way for an App to sign in from Actions with the run's OIDC token, so the App has no private key at all. It works only for an App owned by an organisation and installable "Only on this account". An organisation owner must create a federation policy for it, and `actions/create-github-app-token` uses it when no private key is given. It is in public preview, so this example still uses keys. When it is generally available, the two secrets above are the only thing to remove.

---

## 8. First apply, then the first application change

**8.1 Turn on Actions** in both repositories:

```bash
for r in "$APP_REPO" "$INFRA_REPO"; do gh api -X PUT "repos/$r/actions/permissions" -F enabled=true; done
```

**8.2 Run the infrastructure chain.** Nothing has been pushed since Actions was turned on, so start the workflow yourself:

```bash
gh workflow run terraform.yml --repo "$INFRA_REPO" --ref main
```

In *Actions → terraform*, each part is planned, then that saved plan is applied, in this order:

1. `global`: the registry and the `build` role. On the application repository it writes the four repository variables and the `main` ruleset.
2. `staging`: `platform` (network, cluster, `deploy-staging` role, the `staging` environment and its variables), then `cluster` (the `app` namespace and its quotas).
3. `production`, the same, after a **reviewer** approves the `infra-production` job. The reviewer cannot be the person who started the run.

**Check:**

```bash
gh variable list --repo "$APP_REPO"
```

It lists `AWS_BUILD_ROLE_ARN`, `AWS_REGION`, `ECR_REGISTRY` and `ECR_REPOSITORY`. Then:

```bash
aws eks describe-cluster --name staging --query cluster.status
```

It prints `"ACTIVE"`, and the same for `production`. A test in the stack keeps these variable names equal to what the pipeline reads, so the pipeline needs nothing set by hand.

**8.3 Open the first pull request on the application repository.** Clone it and copy the pipeline and the starter service:

```bash
cd .. && gh repo clone "$APP_REPO" && cd my-service
git switch -c first-release
P=../portfolio/catalog
mkdir -p .github/workflows
cp "$P"/pipelines/devops/scaleup/.github/workflows/*.yml .github/workflows/
cp "$P/pipelines/devops/scaleup/.github/dependabot.yml" .github/
cp "$P/pipelines/devops/scaleup/Dockerfile" "$P/pipelines/devops/scaleup/.dockerignore" .
cp -R "$P/pipelines/devops/scaleup/deploy" "$P/pipelines/devops/scaleup/scripts" .
cp -R "$P/starters/node-service/." .
git checkout README.md   # keep your repository's README, not the starter's
```

The starter service meets the pipeline's [repository contract](../../../pipelines/devops/scaleup/README.md#5-repository-contract):

- `db:migrate` and `test:integration`, which `ci.yml` runs against a temporary PostgreSQL;
- a `/health` endpoint, which the chart's readiness probe and `helm test` call;
- port 8080, the chart's `containerPort`.

This stack creates no database. The service runs without one, and PostgreSQL appears only in CI. Read the [starter's README](../../../starters/node-service/README.md) before replacing it with your own service.

Optionally, run the checks the pipeline will run:

```bash
npm ci && npm run lint && npm run typecheck && npm test
```

Then push the branch and open the pull request:

```bash
git add -A
git commit -m "Service, Helm chart and delivery pipeline"
git push -u origin first-release
gh pr create --repo "$APP_REPO" --fill
```

On the pull request, `ci.yml` runs and reports `ci-ok`, the one check the ruleset requires. The reviewer approves, and you merge.

**8.4 Watch the release.** In *Actions → release*:

1. `Build, push & attest` builds the image once and pushes it to ECR by digest.
2. `Staging` runs `helm upgrade` in the `app` namespace, then `helm test`.
3. `Production` waits for the reviewer, then deploys the **same digest**. If `helm test` fails, the release is rolled back.

**Check.** Each deploy job ends with `helm test` passing: a pod inside the cluster requested `/health` and got 200. The repository's *Deployments* page shows both environments, each linked to its `APP_URL`.

People have no access inside the clusters by default. Only each environment's Terraform apply role administers its cluster, which is the point of this tier. To give someone access to read inside a cluster, add their role to `admin_principal_arns` or to `viewer_principal_arns` in [`modules/environment/main.tf`](./modules/environment/main.tf), through a reviewed pull request.

**8.5 From now on**, every change goes through a pull request in its repository:

- A pull request on the infrastructure repository shows the five plans in its job summaries. Merging it applies them in order.
- A pull request on the application repository runs `ci.yml`. Merging it releases.

---

## 9. What the bootstrap and Terraform set, and what you set

| Where | Set by Terraform | Set by you |
|---|---|---|
| Infrastructure repository, variables | `APP_REPOSITORY`, `AWS_REGION`, `OIDC_SUBJECT_FORMAT`, `PRODUCTION_REVIEWERS`, `TF_PLAN_ROLE_ARN`, `TF_STATE_BUCKET` (bootstrap) | `GH_PLAN_APP_CLIENT_ID`, `GH_APPLY_APP_CLIENT_ID` (§7) |
| Infrastructure repository, secrets | none | `GH_PLAN_APP_KEY` (repository), `GH_APPLY_APP_KEY` (each `infra-*` environment) |
| `infra-*` environments | `TF_APPLY_ROLE_ARN`, branch rule `main`; reviewers on `infra-production` (bootstrap) | none |
| Application repository, variables | `AWS_BUILD_ROLE_ARN`, `AWS_REGION`, `ECR_REGISTRY`, `ECR_REPOSITORY` (`global`) | none |
| `staging`, `production` environments | `AWS_DEPLOY_ROLE_ARN`, `EKS_CLUSTER`, `APP_URL`, branch rule `main`; reviewers on `production` (`envs/<env>/platform`) | none |
| Rulesets on `main` | Both repositories (bootstrap, `global`) | none |

Terraform never writes a secret, so nothing secret ends up in its state.

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| Bootstrap: the GitHub provider answers 401 or 403 | `GITHUB_TOKEN` is not set, or is not an administrator's token | `export GITHUB_TOKEN="$(gh auth token)"` as an admin of both repositories |
| Bootstrap: the `import` of the bucket fails | The bucket does not exist under that name, or is in another region | Use the same `BUCKET` and `REGION` as in §5 |
| `git push` to `main` refused after §6 | The bootstrap's ruleset: `main` takes pull requests only | By design. Open a pull request |
| Apply job: **No example values left** fails | A `# EXAMPLE` line remains | §2.3, through a pull request |
| Any job: `Not authorized to perform sts:AssumeRoleWithWebIdentity` | The run is not from the expected repository, branch or environment, or `OIDC_SUBJECT_FORMAT` does not match the repository | Applies and deploys run from `main` only. For a repository created before 2026-07-15, re-apply the bootstrap with `-var=subject_format=legacy` |
| The App token step fails | The secret is not the whole `.pem` file, the client ID belongs to the other App, or the App is not installed on the application repository | §7.2–§7.4. The step's log names which of the three |
| `plan (staging/cluster)` fails on a pull request before the first apply | The cluster root needs its cluster to exist | Run §8.2 first, as the README says |
| `production` waits indefinitely | No one other than the person who started the run has approved | A reviewer approves it under *Actions → the run → Review deployments* |
| Deploy: `helm test` fails, then a rollback | The new pods never answer `/health` | Read the deploy job's **Diagnostics** step (pod list and events). The previous release keeps serving |
| `ci-ok` fails at `Integration tests` | `db:migrate` or `test:integration` is missing, or does not read `DATABASE_URL` | The repository contract, §8.3 |

---

## 11. Tear it down

The order matters, and production has deletion protection:

1. **Lift the protection.** In a pull request on the infrastructure repository, set `deletion_protection = false` in `envs/production/platform/main.tf`. Merge it, and approve the production apply.
2. **Destroy the environments and the shared resources**, from your machine, with your administrator sign-in and your own GitHub token. Use the same inputs the workflow passes:

   ```bash
   export GITHUB_TOKEN="$(gh auth token)"
   export TF_VAR_region="$REGION"
   export TF_VAR_subject_format="$(gh variable get OIDC_SUBJECT_FORMAT --repo "$INFRA_REPO")"
   export TF_VAR_app_repository="$(gh variable get APP_REPOSITORY --repo "$INFRA_REPO")"
   export TF_VAR_production_reviewers="$(gh variable get PRODUCTION_REVIEWERS --repo "$INFRA_REPO")"
   for root in envs/production/platform envs/staging/platform global; do
     terraform -chdir="$root" init -backend-config="bucket=${BUCKET}" -backend-config="region=${REGION}"
     terraform -chdir="$root" destroy
   done
   ```

   This order is deliberate. Destroying a cluster also removes its namespace, so the `envs/*/cluster` roots need no destroy of their own: their state files become stale and go with the bucket. ECR refuses to delete a repository that still holds images. If `global` stops there, delete the images first:

   ```bash
   aws ecr batch-delete-image --repository-name app --image-ids "$(aws ecr list-images --repository-name app --query imageIds --output json)"
   ```

   Then destroy again.
3. **The bootstrap.** Its state bucket and KMS key are protected on purpose (`prevent_destroy`). Remove them by hand, so that no command can do it by accident:
   - empty the bucket, every version included, in the S3 console, then delete it;
   - in IAM, delete the `terraform-*` roles, the `platform-boundary` policy and the GitHub OIDC provider;
   - schedule the KMS key for deletion.
4. **GitHub.** Delete the two Apps (*Settings → Developer settings → GitHub Apps → the App → Advanced → Delete*). Then, if you no longer need the repositories, `gh repo delete "$APP_REPO"` and `gh repo delete "$INFRA_REPO"`.

---

## Appendix: every variable and secret

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `AWS_REGION` | Variable, infrastructure repository | Bootstrap (§6) | Your region | `_root.yml`, AWS sign-in and `TF_VAR_region` |
| `TF_STATE_BUCKET` | Variable, infrastructure repository | Bootstrap | Your bucket | `_root.yml`, `init` |
| `TF_PLAN_ROLE_ARN` | Variable, infrastructure repository | Bootstrap | `arn:aws:iam::<account>:role/terraform/terraform-plan` | `_root.yml`, plans |
| `TF_APPLY_ROLE_ARN` | Variable, each `infra-*` environment | Bootstrap | The scope's `terraform-apply-<scope>` role | `_root.yml`, applies |
| `APP_REPOSITORY` | Variable, infrastructure repository | Bootstrap | The application repository, as JSON with numeric IDs | `_root.yml`: `TF_VAR_app_repository`, and the App token's scope |
| `OIDC_SUBJECT_FORMAT` | Variable, infrastructure repository | Bootstrap | `immutable` or `legacy` | `_root.yml`, `TF_VAR_subject_format` |
| `PRODUCTION_REVIEWERS` | Variable, infrastructure repository | Bootstrap | Team and user IDs, as JSON | `_root.yml`, `TF_VAR_production_reviewers` |
| `GH_PLAN_APP_CLIENT_ID` | Variable, infrastructure repository | You (§7.4) | The `infra-reader` App's client ID | `_root.yml`, plans |
| `GH_APPLY_APP_CLIENT_ID` | Variable, infrastructure repository | You (§7.4) | The `infra-writer` App's client ID | `_root.yml`, applies |
| `GH_PLAN_APP_KEY` | **Secret**, infrastructure repository | You (§7.4) | `infra-reader`'s private key, the whole `.pem` | `terraform.yml` → `_root.yml`, plans |
| `GH_APPLY_APP_KEY` | **Secret**, each `infra-*` environment | You (§7.4) | `infra-writer`'s private key | `terraform.yml` → `_root.yml`, applies |
| `AWS_BUILD_ROLE_ARN` | Variable, application repository | `global` (§8.2) | The `build` role | `release.yml`, push to ECR |
| `ECR_REGISTRY` | Variable, application repository | `global` | `<account>.dkr.ecr.<region>.amazonaws.com` | `release.yml` |
| `ECR_REPOSITORY` | Variable, application repository | `global` | `app` | `release.yml` |
| `AWS_REGION` | Variable, application repository | `global` | Your region | `release.yml`, `_deploy.yml` |
| `AWS_DEPLOY_ROLE_ARN` | Variable, `staging` and `production` environments | `envs/<env>/platform` | `deploy-<env>` | `_deploy.yml` |
| `EKS_CLUSTER` | Variable, `staging` and `production` | `envs/<env>/platform` | `staging` or `production` | `_deploy.yml`, `update-kubeconfig` |
| `APP_URL` | Variable, `staging` and `production` | `envs/<env>/platform`, from your `app_url` (§2.3) | Your address | `_deploy.yml`, the deployment's link |
| `GITHUB_TOKEN` | Your shell only, §6 and §11 | You | `gh auth token` | The bootstrap's GitHub provider. Never stored |
