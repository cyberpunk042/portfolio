# Tutorial · DevSecOps · Scale-up: a security repository, an audited AWS account, and a gate on the application

**What you will have at the end.** Two GitHub repositories:

- an **application repository**, running the pipeline. On every change it scans the code with CodeQL and Semgrep, and checks the dependencies, the workflows themselves and the container image. On `main`, it signs the image and publishes it to GitHub's registry.
- a **security repository**, owned by the security team, with the Terraform code that:
  - makes one AWS account auditable: logs nobody can delete, the configuration history of every resource, a score against published standards, vulnerability scans of what is deployed, and one email route for serious findings;
  - adds a `security` ruleset to the application repository: `security-gate` must pass, and high CodeQL alerts block the merge. Application teams cannot switch it off.

Every change to the security settings is a reviewed plan, applied only after a security reviewer who did not start the run approves it. No AWS key is stored anywhere. The only stored secrets are two GitHub App private keys (§5 explains why).

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/devsecops/scaleup/README.md) and the [infrastructure README](./README.md) explain each scanner and control, and why. This page gives the order to do things in, the command or screen that gives every value, and how to check each step. The pipeline README's "One-time setup" asks you to click a ruleset into place. Here, Terraform writes it.

**Time and cost.** About half a day. The AWS services bill by volume:

- Security Hub, per check;
- AWS Config, per configuration item recorded;
- GuardDuty, per event analysed, plus runtime monitoring;
- Inspector, per image and per instance scanned;
- the archive, per gigabyte stored for a year.

For an account with a few dozen resources, expect tens of dollars a month; it grows with the number of resources. Read the free-trial notes in each service's console. Section 11 explains what can and cannot be removed: the archived logs are locked for a year **on purpose**.

**Who does what.**

| Role | Needed for | Rights |
|---|---|---|
| AWS administrator | §4, §6 | `AdministratorAccess` on the account |
| GitHub organisation owner | §2, §5 | Create repositories and teams, register GitHub Apps, apply a security configuration |
| Security reviewers | §7 onward | A GitHub team. They approve each apply; the person who started a run cannot approve it |
| Application team | §2.2, §8 | Write access to the application repository |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `aws`, `gh`, `terraform`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| AWS (Amazon Web Services), IAM (identity and access management) | Amazon's cloud, and its permissions. |
| ARN (Amazon Resource Name) | The full name of an AWS resource, such as a role's. |
| SSO (single sign-on), STS (Security Token Service) | You sign in through IAM Identity Center's SSO; STS issues one-hour credentials to you and to the workflows. |
| OIDC (OpenID Connect) | GitHub gives each run a short-lived OIDC token naming its repository, branch and environment. AWS accepts it instead of a key. |
| KMS (Key Management Service), SNS (Simple Notification Service) | AWS's encryption keys; the topic that emails the alerts. |
| SAST (static application security testing), SCA (software composition analysis), DAST (dynamic application security testing) | Reading code for risky patterns; checking dependencies against known vulnerabilities; probing a running application from outside. |
| ZAP (Zed Attack Proxy) | The DAST scanner the pipeline runs against staging. |
| GHCR (GitHub Container Registry) | GitHub's image registry, where the pipeline publishes the image on `main`. |
| GitHub App, client ID, private key | An identity registered on GitHub, with chosen permissions, installed on chosen repositories. A workflow signs with its private key (a `.pem` file) and gets a one-hour token; the client ID names the App. |
| Repository variable, secret, environment, ruleset | `vars.NAME` and `secrets.NAME` in workflows; a named gate (here `infra-account`, `infra-github`) with reviewers; GitHub's rules on a branch. |
| Terraform state, root, bootstrap | Terraform's record of what it manages, kept in S3 (Simple Storage Service); a folder applied as one unit; the root an administrator applies by hand. |
| JSON (JavaScript object notation) | The text format of `gh api`, read here with `jq`. |

---

## 1. Before you start

**Accounts.**

- A GitHub **organisation** with a team of security reviewers. The security ruleset uses GitHub Code Security: it is included for public repositories and is a paid product for private ones.
- An AWS account where you can sign in as an administrator, on the **paid plan**. A new account starts on the free plan, which leaves out services that could use up its credits: GuardDuty refuses every call there with `SubscriptionRequiredException`, even a read. Upgrade it in *Billing and Cost Management*; remaining credits apply to the bills. Check: `aws freetier get-account-plan-state --region us-east-1 --query accountPlanType` prints `PAID`. See [AWS account plans](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html).

**GitHub plan.** §2 creates **private** repositories, and the bootstrap gives both `infra-*` environments **required reviewers**. In a private repository, required reviewers are offered only by GitHub Enterprise Cloud; on GitHub Free, Pro and Team they work in public repositories only. The other settings the bootstrap writes (environments with their branch rules, the `main` ruleset, the application repository's `security` ruleset) need GitHub Team or Enterprise Cloud in a private repository. So run it either with GitHub Enterprise Cloud and private repositories, or on any organisation plan, GitHub Free included, with public repositories (`--public` instead of `--private`). Public repositories show the code to anyone. The GitHub App keys stay encrypted environment secrets: GitHub passes no secret to a workflow started from a fork, and these environments accept `main` only. GitHub Code Security, which the `security` ruleset needs, is also included for public repositories. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

**Tools**, on your machine. Run each line's check:

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| AWS CLI | version 2 | [AWS CLI install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | `aws --version` |
| Terraform | 1.17.x (the workflow pins 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |

---

## 2. The two repositories

### 2.1 Create them

```bash
gh auth login
ORG=my-org
gh repo create "$ORG/my-service"     --private --add-readme
gh repo create "$ORG/security-infra" --private --add-readme
gh api -X PUT "repos/$ORG/security-infra/actions/permissions" -F enabled=false
```

Only the security repository has Actions turned off until §7: its workflow needs settings that the bootstrap writes. If you already have an application repository, use it instead of `my-service`.

### 2.2 The application repository: pipeline and service

```bash
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git portfolio
gh repo clone "$ORG/my-service" && cd my-service
P=../portfolio/catalog
mkdir -p .github/workflows
cp "$P"/pipelines/devsecops/scaleup/.github/workflows/*.yml .github/workflows/
cp "$P/pipelines/devsecops/scaleup/.github/dependabot.yml" .github/
cp -R "$P/pipelines/devsecops/scaleup/.zap" .
cp "$P/pipelines/devsecops/scaleup/.gitleaks.toml" "$P/pipelines/devsecops/scaleup/Dockerfile" .
cp -R "$P/starters/node-service/." .
git checkout README.md                                   # keep this repository's README
cp "$P/pipelines/devsecops/scaleup/.dockerignore" .      # the pipeline's ignore list
git add -A && git commit -m "Service and DevSecOps pipeline" && git push origin HEAD:main
cd ..
```

What each part is for:

- The [starter service](../../../starters/node-service/README.md) is a small Node.js service. The pipeline's [repository contract](../../../pipelines/devsecops/scaleup/README.md#5-repository-contract) asks for a `Dockerfile` at the root, which this pipeline's Dockerfile provides. With your own service, keep your code and take only the pipeline's files.
- CodeQL analyses the languages listed in `devsecops.yml` (`codeql-languages`): `javascript-typescript` and `actions`. Edit that list for other languages.
- On `main`, the run publishes the image to `ghcr.io/<owner>/<repository>`. The first push from the workflow creates the package and links it to the repository.

**Check:** *Actions → devsecops* is green. *Security → Code scanning* lists CodeQL, Semgrep, zizmor and Trivy as tools.

### 2.3 The security repository: the stack

```bash
gh repo clone "$ORG/security-infra" && cd security-infra
cp -R ../portfolio/catalog/infrastructure/devsecops/scaleup/. .
rm catalog.yaml TUTORIAL.md
```

Push it in §6.2, after you have filled in the settings.

---

## 3. Collect your values

```bash
cat > ~/devsecops-scaleup.env <<'EOF'
export ORG="my-org"
export APP_REPO="$ORG/my-service"
export SEC_REPO="$ORG/security-infra"
export REVIEWERS_TEAM="security-reviewers"
export AWS_PROFILE="admin"
export REGION="ca-central-1"
EOF
source ~/devsecops-scaleup.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| Account ID | The account being secured | `aws sts get-caller-identity --query Account --output text` | `bootstrap/terraform.tfvars` `account_id`; variable `AWS_ACCOUNT_ID` |
| `REGION` | Home region of the baseline | Your choice | `region`; variable `AWS_REGION` |
| State bucket | Terraform's state | `tfstate-security-<account-id>`, created in §4 | `state_bucket`; variable `TF_STATE_BUCKET` |
| Repository numeric IDs | What AWS and the rules trust. A name can be registered again; an ID cannot be reused | `gh api "repos/$SEC_REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'`, and the same for `$APP_REPO` | `security_repository`, `app_repository`; variable `APP_REPOSITORY` |
| Security reviewers | Who approves every apply | `gh api "orgs/$ORG/teams/$REVIEWERS_TEAM" --jq .id` | `security_reviewers` |
| Two Apps' client IDs | Terraform's access to the application repository's rules | §5 | `github_apps`; variables `GH_PLAN_APP_CLIENT_ID` and `GH_APPLY_APP_CLIENT_ID`, written by the bootstrap |
| Two Apps' private keys | The same Apps' credentials | §5 | Secrets `GH_PLAN_APP_KEY` and `GH_APPLY_APP_KEY`, set by you (§7) |
| Alert addresses, security contact, budget | Who is told; who AWS contacts; when spend alerts | Your security team | `account/terraform.tfvars` |

---

## 4. Sign in to AWS and create the state bucket

Sign in with IAM Identity Center when the account belongs to an organization. A standalone account cannot use Identity Center to sign in to AWS; use `aws login --profile admin` instead, as the [Startup tutorial](../startup/TUTORIAL.md#4-sign-in-to-aws) explains.

```bash
aws configure sso --profile admin   # once
aws sso login --profile admin
export ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
export BUCKET="tfstate-security-${ACCOUNT_ID}"
printf 'export ACCOUNT_ID="%s"\nexport BUCKET="%s"\n' "$ACCOUNT_ID" "$BUCKET" >> ~/devsecops-scaleup.env
aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" --create-bucket-configuration LocationConstraint="$REGION"
```

In `us-east-1`, leave out `--create-bucket-configuration`. Leave the bucket's other settings alone: the bootstrap adopts it and sets them.

**Check:**

```bash
aws s3api head-bucket --bucket "$BUCKET"
```

It returns without an error.

---

## 5. Register the two GitHub Apps, and turn on Code Security

**Why Apps.** The `github` root writes a ruleset on the **application** repository. The workflow's own token reaches only the repository it runs in, the security repository, so a GitHub App is needed. There are two because a pull request can edit the workflow: the key a pull-request job can reach must be unable to write.

For each App, open *your organisation's Settings → Developer settings → GitHub Apps → New GitHub App*:

| Field | `security-reader` | `security-writer` |
|---|---|---|
| Name | Unique on GitHub, e.g. `my-org-security-reader` | e.g. `my-org-security-writer` |
| Homepage URL | The security repository's URL | The same |
| Webhook | Clear **Active** | The same |
| Repository permissions | **Administration: Read-only** (Metadata: Read-only, automatic) | **Administration: Read and write** |
| Where can this GitHub App be installed? | **Only on this account** | The same |

After creating each one:

1. Copy the **Client ID** from *General*. It starts with `Iv`, and it is not the App ID.
2. Choose *Private keys → Generate a private key*, which downloads a `.pem` file. GitHub keeps no copy of it.
3. Choose *Install App → your organisation → Only select repositories → `my-service`*. The application repository is the only one these Apps act on.

**Code Security and secret protection.** As an organisation owner, open *Settings → Advanced Security → Configurations*. Apply a configuration that turns on **GitHub Code Security** and **Secret Protection** (secret scanning with push protection) to `my-service`. The stack leaves this to the organisation's configuration, by design (README §8).

**Keyless option, in preview.** GitHub is previewing OIDC sign-in for Apps from Actions, with no private key. It requires an organisation-owned App installable "Only on this account", and a federation policy created by an owner. `actions/create-github-app-token` uses it when no key is given. These examples keep keys until it is generally available.

---

## 6. Settings, push, and the bootstrap

### 6.1 Fill in the settings

**The baseline:** in `account/terraform.tfvars`, replace each value marked `# EXAMPLE`, then delete the comment:

- `alert_emails`;
- `security_contact`: `email` and `phone`;
- `monthly_budget_usd`.

The apply job refuses to run while an `# EXAMPLE` comment remains.

**The bootstrap:**

```bash
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars
```

In it, set:

| Input | Value |
|---|---|
| `account_id`, `region`, `state_bucket` | From §3 and §4 |
| `security_repository`, `app_repository` | The output of the `gh api …` commands in §3 |
| `security_reviewers` | `{ teams = [<the team ID>] }` |
| `github_apps` | `plan_client_id`: the reader's client ID. `apply_client_id`: the writer's client ID |

`bootstrap/terraform.tfvars` is ignored by Git.

**Check:**

```bash
grep -rn '# EXAMPLE' --include='*.tfvars' account
```

It prints nothing.

### 6.2 Push

Push before the bootstrap. Its ruleset then requires reviewed pull requests on the security repository:

```bash
git add -A && git commit -m "Security baseline and application gate" && git push origin HEAD:main
```

### 6.3 Apply the bootstrap

The bootstrap creates:

- the OIDC trust;
- `terraform-plan`, which only reads;
- `terraform-apply-account`, limited to the baseline's services, and `terraform-apply-github`, which has no AWS permission beyond its own state;
- on the security repository: the `infra-account` and `infra-github` environments, each requiring a security reviewer; the variables; and the `main` ruleset.

```bash
terraform -chdir=bootstrap init -backend-config="bucket=${BUCKET}" -backend-config="region=${REGION}"
GITHUB_TOKEN="$(gh auth token)" terraform -chdir=bootstrap apply
```

**Check:**

```bash
gh variable list --repo "$SEC_REPO"
```

It lists `APP_REPOSITORY`, `AWS_ACCOUNT_ID`, `AWS_REGION`, `GH_APPLY_APP_CLIENT_ID`, `GH_PLAN_APP_CLIENT_ID`, `TF_PLAN_ROLE_ARN` and `TF_STATE_BUCKET`. Both `infra-*` environments have a `TF_APPLY_ROLE_ARN`.

---

## 7. The two private keys, then the first apply

**7.1 Store the keys.** The reader's key goes at repository level. The writer's key goes only on `infra-github`, which accepts `main` only and requires a reviewer:

```bash
gh secret set GH_PLAN_APP_KEY                     --repo "$SEC_REPO" < ~/Downloads/my-org-security-reader.*.private-key.pem
gh secret set GH_APPLY_APP_KEY --env infra-github --repo "$SEC_REPO" < ~/Downloads/my-org-security-writer.*.private-key.pem
```

Then delete both `.pem` files from your machine.

**Check:**

```bash
gh secret list --repo "$SEC_REPO"
gh secret list --env infra-github --repo "$SEC_REPO"
```

**7.2 Run it.**

```bash
gh api -X PUT "repos/$SEC_REPO/actions/permissions" -F enabled=true
gh workflow run terraform.yml --repo "$SEC_REPO" --ref main
```

The run checks the code, then plans `account` and `github`. For each part, the saved plan waits on its `infra-*` environment until a **security reviewer** approves it. The reviewer must not be the person who started the run. Read the plan in the job summary before approving.

- `account`:
  - CloudTrail into an archive bucket with Object Lock, which refuses deletion for a year;
  - AWS Config;
  - Security Hub, with two standards;
  - GuardDuty, with runtime monitoring;
  - Inspector and Access Analyzer;
  - the alert routing, the security contact and the budget.
- `github`: the `security` ruleset on `my-service`.

**Check:**

```bash
gh api "repos/$APP_REPO/rulesets" --jq '.[].name'
aws securityhub get-enabled-standards --query 'StandardsSubscriptions[].StandardsArn'
```

The first lists `security`; the second lists the two standards.

---

## 8. Confirm alerts, and see the gate work

**8.1 Alerts.** Each address in `alert_emails` receives an AWS email, *Subscription Confirmation*. Open it and confirm. Until an address confirms, nothing reaches it.

**Check:**

```bash
aws sns list-subscriptions --query "Subscriptions[].[Endpoint,SubscriptionArn]" --output table
```

No line shows `PendingConfirmation`.

**8.2 The first score.** Security Hub scores the account once Config has recorded it, within a day. Read the failed controls before disabling any: README §7 says how, with a reason.

**8.3 The gate.** On `my-service`, open a pull request with any change. It cannot merge until:

- `security-gate` passes;
- CodeQL has reported for that pull request with no new **high or critical** alert.

Repository administrators cannot bypass this either: the ruleset has no bypass list.

**8.4 DAST.** `dast.yml` runs ZAP's baseline scan when a deployment to an environment named `staging` succeeds. This pair deploys nothing itself. Once your delivery pipeline deploys to a `staging` environment, the scan follows. Until then, run it by hand against an address you own:

```bash
gh workflow run dast.yml --repo "$APP_REPO" -f target=https://staging.example.com
```

---

## 9. Working with it from now on

| What | Where |
|---|---|
| A security setting | Pull request on `security-infra` → read both plans → merge → a security reviewer approves each `infra-*` environment |
| A finding | Security Hub, in `REGION`. Set its workflow status, so that it stops being re-sent |
| A false positive in the pipeline | Pipeline README, [Operating it](../../../pipelines/devsecops/scaleup/README.md#7-operating-it): dismiss with a reason, never silently |
| Roles, environments, reviewers | `bootstrap/`, through a pull request, then re-applied by an administrator as in §6.3 |

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| Apply job: **No example values left** fails | A `# EXAMPLE` comment remains in `account/terraform.tfvars` | §6.1, through a pull request |
| `plan (github)` fails at the token step | `GH_PLAN_APP_KEY` is not the whole `.pem`, the client ID in `bootstrap/terraform.tfvars` belongs to the other App, or the App is not installed on `my-service` | §5, §7.1; re-apply the bootstrap if a client ID was wrong |
| `apply (github)` cannot read `GH_APPLY_APP_KEY` | The secret was set at repository level, not on `infra-github` | §7.1 |
| Any job: `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Wrong repository IDs, or a repository created before 2026-07-15 that uses the legacy subject format | Fix `bootstrap/terraform.tfvars` (`subject_format = "legacy"` if so), re-apply |
| An apply waits indefinitely | The only reviewer started the run, and self-review is refused | Another member of the security team approves |
| Every pull request on `my-service` is blocked | CodeQL did not upload a result for it, or Code Security is off | `devsecops.yml` must run on pull requests; §5, Code Security |
| `apply (account)`: `AccessDenied` | The change reaches outside the apply role's policy | By design; extend `local.account_statements` in the bootstrap, reviewed |
| No alert email | Subscription not confirmed | §8.1 |

---

## 11. Tear it down

1. **The application gate.** Running `terraform destroy` on the `github` root with the writer App removes the `security` ruleset. You can also delete the ruleset in *Settings → Rules* of `my-service`.
2. **The baseline.** Its archive bucket uses Object Lock. Each log file is retained for `log_lock.days` (365 by default) from when it was written:
   - in the default `GOVERNANCE` mode, an account administrator can lift the retention with the `s3:BypassGovernanceRetention` permission. No Terraform role has that permission;
   - in `COMPLIANCE` mode, nobody can, not even the root user, until each file's retention ends.

   That is the control, not a defect. Remove the rest of the baseline the way the [Startup tutorial](../startup/TUTORIAL.md#11-tear-it-down) describes: take the protected resources out of Terraform's state (the archive, the Config history and access-log buckets, and the baseline key), then run `terraform destroy` as an administrator. Turning off Security Hub, Config, GuardDuty and Inspector stops their bills.
3. **The bootstrap.** Delete the state bucket, the key and the roles by hand, as in the Startup tutorial.
4. **GitHub.** Delete the two Apps, and the repositories you no longer need.

---

## Appendix: every variable and secret

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `AWS_ACCOUNT_ID` | Variable, security repository | Bootstrap (§6.3) | Your account ID | `_root.yml`, `TF_VAR_account_id` |
| `AWS_REGION` | Variable, security repository | Bootstrap | Your region | `_root.yml` |
| `TF_STATE_BUCKET` | Variable, security repository | Bootstrap | `tfstate-security-<account-id>` | `_root.yml`, `init` |
| `TF_PLAN_ROLE_ARN` | Variable, security repository | Bootstrap | `…:role/terraform/terraform-plan` | `_root.yml`, plans |
| `TF_APPLY_ROLE_ARN` | Variable, `infra-account` and `infra-github` | Bootstrap | `terraform-apply-account`, `terraform-apply-github` | `_root.yml`, applies |
| `APP_REPOSITORY` | Variable, security repository | Bootstrap | The application repository, as JSON with numeric IDs | `_root.yml`: `TF_VAR_app_repository`, and the App token's scope |
| `GH_PLAN_APP_CLIENT_ID` | Variable, security repository | Bootstrap, from your `github_apps` | `security-reader`'s client ID | `_root.yml`, plans |
| `GH_APPLY_APP_CLIENT_ID` | Variable, security repository | Bootstrap, from your `github_apps` | `security-writer`'s client ID | `_root.yml`, applies |
| `GH_PLAN_APP_KEY` | **Secret**, security repository | You (§7.1) | `security-reader`'s private key | `terraform.yml` → `_root.yml`, plans |
| `GH_APPLY_APP_KEY` | **Secret**, `infra-github` environment | You (§7.1) | `security-writer`'s private key | `terraform.yml` → `_root.yml`, the `github` apply |
| `GITHUB_TOKEN` | Workflow token, application repository | GitHub, per run | — | `_container.yml`: push and sign the image to GHCR. Never stored |
| `GITHUB_TOKEN` | Your shell only, §6.3 | You | `gh auth token` | The bootstrap's GitHub provider |
