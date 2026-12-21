# Tutorial · DevSecOps · Enterprise: an AWS organisation and a GitHub organisation, secured as code

**What you will have at the end.** A **security repository**, owned by the security team, whose Terraform code has set up the following.

In AWS:

- a log archive in its own account, where audit logs are locked so that nobody can delete them before they expire;
- detection run from a security account for every account of the organisation, existing and new: GuardDuty, Security Hub, Inspector, Access Analyzer and AWS Config;
- organisation policies that no account administrator can lift.

In GitHub:

- only allow-listed actions, pinned to a commit, may run;
- workflow tokens are read-only by default;
- every repository's default branch requires the organisation's central security workflow, and CodeQL results.

In each application repository, the pipeline gates every change: secrets, code, dependencies, the image (scanned, then published, signed and attested), and a dynamic scan of the running image.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/devsecops/enterprise/README.md) and the [infrastructure README](./README.md) describe each control, its threat model and its limits. This page gives:

- the order, which matters here: two bootstrap applies with the log archive between them, and guardrails rolled out to a test unit first;
- the command or console screen that gives every value;
- a check after each step.

It also states plainly the two pieces this catalogue does not ship: the **central security workflow** and the **DAST cluster**.

**Time and cost.** Several days of elapsed time, most of it reviews and a careful guardrail roll-out. The services bill per account and per volume: GuardDuty, Security Hub, Inspector, Config, and the archive's storage. Estimate them for your number of accounts before you start. Section 12 explains what can be removed and what cannot: a `COMPLIANCE` lock cannot be lifted by anyone, **by design**.

**Who does what.** This tier separates duties; one person cannot complete it alone.

| Role | Needed for | Rights |
|---|---|---|
| AWS organisation administrator | §4, §6, §8 | The management account, and `OrganizationAccountAccessRole` in the security and log-archive accounts |
| GitHub organisation owner | §2, §5, §10 | GitHub Enterprise Cloud: register Apps, apply security configurations, own organisation rulesets |
| Security team, platform team | §7 onward | Code owners of the security repository (two reviews, one by a code owner) |
| Security reviewers | §7 onward | A GitHub team. They approve every apply; the person who started a run cannot approve it |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `aws`, `gh`, `terraform`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| AWS (Amazon Web Services), IAM (identity and access management) | Amazon's cloud, and its permissions. |
| ARN (Amazon Resource Name) | The full name of an AWS resource. |
| SSO (single sign-on), STS (Security Token Service) | People sign in through IAM Identity Center's SSO; STS issues the one-hour credentials. |
| OIDC (OpenID Connect) | GitHub gives each run a short-lived OIDC token naming its repository, branch and environment. AWS accepts it instead of a key. |
| OU (organisational unit) | A group of accounts in AWS Organizations, to which policies attach. |
| SCP (service control policy), RCP (resource control policy) | Organisation policies capping what identities in an account may do (SCP), and who may reach its resources (RCP). |
| EC2 (Elastic Compute Cloud), EKS (Elastic Kubernetes Service) | AWS's virtual machines, and its managed Kubernetes. |
| KMS (Key Management Service), SNS (Simple Notification Service) | AWS's encryption keys; the topic that emails alerts. |
| SAST, SCA, DAST (static, software-composition, dynamic application security testing) | Reading code; checking dependencies; probing the running application. |
| ZAP (Zed Attack Proxy) | The DAST scanner. |
| GHCR (GitHub Container Registry) | Where the pipeline publishes signed images. |
| GitHub App, client ID, private key | An identity registered on GitHub with chosen permissions. A workflow signs with its private key (a `.pem` file) and gets a one-hour token; the client ID names the App. |
| Repository variable, secret, environment, ruleset | `vars.NAME` and `secrets.NAME` in workflows; a named gate with reviewers; GitHub's rules on branches, here also at organisation level. |
| Terraform state, root, bootstrap | Terraform's record of what it manages, kept in S3 (Simple Storage Service); a folder applied as one unit; the root an administrator applies by hand. |
| JSON (JavaScript object notation) | The text format of `gh api` and of some variables. |

---

## 1. Before you start

**Accounts.**

- An AWS organisation with all features enabled, and two member accounts created through AWS Organizations: **security** and **log-archive**. Creating them through Organizations is what gives them `OrganizationAccountAccessRole`.
- A **test OU** with at least one non-production account, where the guardrails go first.
- **GitHub Enterprise Cloud**, with GitHub Code Security and Secret Protection for private repositories, and teams `security-team`, `platform-team` and `security-reviewers`.

**GitHub plan: GitHub Enterprise Cloud.** The security repository is **private** (§2), and the bootstrap gives its environments **required reviewers**, which GitHub offers in private repositories only with GitHub Enterprise Cloud; GitHub Code Security and Secret Protection are paid products for private repositories. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

**Tools.** Run each line's check:

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| AWS CLI | version 2 | [AWS CLI install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | `aws --version` |
| Terraform | 1.17.x (the workflow pins 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |

---

## 2. The security repository

```bash
gh auth login
ORG=my-org
gh repo create "$ORG/security-baseline" --private --clone && cd security-baseline && git branch -M main
gh api -X PUT "repos/$ORG/security-baseline/actions/permissions" -F enabled=false
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
cp -R ../portfolio/catalog/infrastructure/devsecops/enterprise/. .
rm catalog.yaml TUTORIAL.md
```

Actions stay off until §7, because the workflow needs settings the bootstrap writes.

---

## 3. Collect your values

```bash
cat > ~/devsecops-enterprise.env <<'EOF'
export ORG="my-org"
export SEC_REPO="$ORG/security-baseline"
export REGION="ca-central-1"
export MGMT_ID="111111111111"
export SECURITY_ID="222222222222"
export LOG_ARCHIVE_ID="333333333333"
export AWS_PROFILE="management"
EOF
source ~/devsecops-enterprise.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| Account IDs | Management, security, log-archive | `aws organizations list-accounts --query 'Accounts[].[Name,Id]' --output table` | `bootstrap/terraform.tfvars` `accounts`; variable `ACCOUNTS` |
| Organisation ID | `o-…` | `aws organizations describe-organization --query Organization.Id --output text` | `organization_id`; variable `ORGANIZATION_ID` |
| Trusted services | Services the organisation already trusts, which the bootstrap must keep | `aws organizations list-aws-service-access-for-organization` | `extra_service_access_principals` (every one that is not a security service) |
| `REGION` | Home region; the region guardrail keeps workloads in it | Your choice | `region`; variable `AWS_REGION` |
| State bucket | In the security account | `tfstate-security-<security-id>`, §4 | `state_bucket`; variable `TF_STATE_BUCKET` |
| Security repository IDs | What AWS trusts | `gh api "repos/$SEC_REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | `security_repository` |
| Security reviewers | Who approves applies | `gh api "orgs/$ORG/teams/security-reviewers" --jq .id` | `security_reviewers` |
| Two Apps | Terraform's access to the GitHub organisation | §5 | `github_apps`; variables `GH_PLAN_APP_CLIENT_ID` and `GH_APPLY_APP_CLIENT_ID`; secrets `GH_PLAN_APP_KEY` and `GH_APPLY_APP_KEY` |
| Log key ID | The archive's key, which the security services use | Output of the log archive, §8 | `security/terraform.tfvars` `log_key_id` |
| Alert addresses | Who receives high and critical findings | Your security team | `security/terraform.tfvars` `alert_emails` |
| Central workflow repository ID | The repository holding the organisation's required workflow | §10.1 | `github/terraform.tfvars` `required_workflow.repository_id` |

---

## 4. Sign in, and create the state bucket in the security account

```bash
aws configure sso --profile management   # once: the management account, an administrator permission set
aws sso login --profile management
aws sts get-caller-identity              # Check: the management account
```

Add a profile that reaches the security account through the organisation's role. Append it to `~/.aws/config`:

```ini
[profile security-admin]
role_arn = arn:aws:iam::222222222222:role/OrganizationAccountAccessRole
source_profile = management
region = ca-central-1
```

```bash
export BUCKET="tfstate-security-${SECURITY_ID}"
echo "export BUCKET=\"$BUCKET\"" >> ~/devsecops-enterprise.env
aws s3api create-bucket --profile security-admin --bucket "$BUCKET" --region "$REGION" \
  --create-bucket-configuration LocationConstraint="$REGION"
```

In `us-east-1`, leave out `--create-bucket-configuration`.

**Check:**

```bash
aws s3api head-bucket --profile security-admin --bucket "$BUCKET"
```

It returns without an error.

---

## 5. Register the two GitHub Apps, and the organisation's security configuration

These Apps manage organisation-wide settings: Actions policy, workflow permissions, the organisation ruleset. A workflow's own token cannot reach those. There are two because a pull request can edit the workflow, so the key a pull-request job can reach must be read-only.

For each App, open *your organisation's Settings → Developer settings → GitHub Apps → New GitHub App*. Clear **Webhook → Active**, and choose **Only on this account**.

| App | Organisation permissions | Repository permissions | Install on |
|---|---|---|---|
| `security-reader` | **Administration: Read-only** | Administration: Read-only | The organisation, **All repositories** |
| `security-writer` | **Administration: Read and write** | Administration: Read and write | The organisation, **All repositories** |

After creating each App:

- note its **Client ID** (on *General*; it is not the App ID);
- choose *Private keys → Generate a private key*, which downloads a `.pem` file;
- choose *Install App → your organisation*.

**Security configuration.** As an owner, open *Settings → Advanced Security → Configurations*. Apply a configuration with **GitHub Code Security** and **Secret Protection** to every repository. Choose **default setup** for CodeQL: §10 explains why the central workflow cannot run CodeQL itself.

**Keyless option, in preview.** GitHub previews OIDC sign-in for organisation-owned Apps installable "Only on this account", with a federation policy and no private key. `actions/create-github-app-token` uses it when no key is given. These examples keep keys until it is generally available.

---

## 6. Settings, push, and the first bootstrap apply

### 6.1 Replace every example value

```bash
grep -rn '# EXAMPLE' --include='*.tf' --include='*.tfvars' .
grep -n '@ORG/' .github/CODEOWNERS
```

| File | Now | Later |
|---|---|---|
| `.github/CODEOWNERS` | Replace `@ORG` with `@my-org`. Keep or rename the two teams | — |
| `log-archive/terraform.tfvars` | `log_lock`: **start with `{ mode = "GOVERNANCE", days = 1 }`** while you try the stack | `COMPLIANCE`, once you are sure. It cannot be shortened or removed for logs already written |
| `security/terraform.tfvars` | `alert_emails` | `log_key_id`, in §8 |
| `github/terraform.tfvars` | Leave the two example values in place | `required_workflow.repository_id` and `excluded_repositories`, in §10 |
| `organization/terraform.tfvars` | Add `policy_targets = ["ou-xxxx-xxxxxxxx"]`, your **test OU** | Remove it, to attach the policies to the root, in §9 |

The apply job of each root refuses to run while a `# EXAMPLE` comment remains in that root. The `security` and `github` roots therefore wait until §8 and §10, by design.

### 6.2 The bootstrap's inputs

```bash
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars
```

In it, set:

- `accounts` (`management`, `security`, `log_archive`), `organization_id`, `region` and `state_bucket`;
- `security_repository`, `security_reviewers`, and `github_apps` (the two client IDs);
- `extra_service_access_principals`: every service from §3's list that is not one of the security services, for example `sso.amazonaws.com`. A service left out loses its organisation access.

The file is ignored by Git.

### 6.3 Push

The bootstrap then protects `main`: two reviews, one by a code owner, and `terraform-ok`.

```bash
git add -A && git commit -m "Organisation security baseline" && git push -u origin main
```

### 6.4 First apply

```bash
terraform -chdir=bootstrap init -backend-config="bucket=${BUCKET}" -backend-config="region=${REGION}" \
  -backend-config="assume_role={role_arn=\"arn:aws:iam::${SECURITY_ID}:role/OrganizationAccountAccessRole\"}"
GITHUB_TOKEN="$(gh auth token)" terraform -chdir=bootstrap apply
```

**Read this plan with care.** It changes the organisation itself:

- trusted services, policy types, delegated administrators and the delegation policy;
- the OIDC provider and every CI role;
- the security repository's environments, variables and ruleset.

**Check:**

```bash
gh variable list --repo "$SEC_REPO"
```

It lists `ACCOUNTS`, `AWS_REGION`, `GH_APPLY_APP_CLIENT_ID`, `GH_PLAN_APP_CLIENT_ID`, `ORGANIZATION_ID`, `TF_PLAN_ROLE_ARN` and `TF_STATE_BUCKET`. Each environment (`infra-log-archive`, `infra-security`, `infra-organization` and `infra-github`) has a `TF_APPLY_ROLE_ARN`. Also run:

```bash
aws organizations list-delegated-administrators
```

It lists the security account.

---

## 7. The two private keys, and Actions

```bash
gh secret set GH_PLAN_APP_KEY                     --repo "$SEC_REPO" < ~/Downloads/my-org-security-reader.*.private-key.pem
gh secret set GH_APPLY_APP_KEY --env infra-github --repo "$SEC_REPO" < ~/Downloads/my-org-security-writer.*.private-key.pem
gh api -X PUT "repos/$SEC_REPO/actions/permissions" -F enabled=true
```

Delete both `.pem` files. The writer's key lives only on `infra-github`, which accepts `main` only and requires a security reviewer.

**Check:**

```bash
gh secret list --repo "$SEC_REPO"
gh secret list --env infra-github --repo "$SEC_REPO"
```

---

## 8. The log archive, then the second bootstrap apply

**8.1 Apply the log archive.**

```bash
gh workflow run terraform.yml --repo "$SEC_REPO" --ref main
```

The run plans every root. Approve **`infra-log-archive`** only, after reading its plan: the log key, the audit archive with Object Lock, and the Config history bucket. The `security` and `github` applies stop at **No example values left**, which is expected until §8.3 and §10. Leave `infra-organization` unapproved until §9.

**8.2 Second bootstrap apply.** Set `log_archive_ready = true` in `bootstrap/terraform.tfvars`, then apply:

```bash
GITHUB_TOKEN="$(gh auth token)" terraform -chdir=bootstrap apply
```

This creates the **organisation trail** and the management account's Config recorder, both writing to the archive.

**Check:**

```bash
aws cloudtrail describe-trails --query 'trailList[?IsOrganizationTrail].Name'
```

It prints the trail.

**8.3 Hand the log key to the security root.** The log archive's apply job prints its outputs; `log_key_arn` ends in `key/<key-id>`. You can also read it in the log-archive account, through the organisation's role:

```bash
aws kms describe-key --key-id alias/org-audit-logs --query KeyMetadata.KeyId --output text \
  --profile log-archive-admin
```

That profile is defined like `security-admin` in §4, with the log-archive account's ID in `role_arn`. Put the key ID in `security/terraform.tfvars` as `log_key_id`, and delete that line's `# EXAMPLE` comment. Make the change through a pull request: two reviews, one of them by a code owner.

---

## 9. Detection and guardrails

**9.1 Merge the pull request from §8.3.** On `main`, approve **`infra-security`** after reading its plan:

- GuardDuty, Security Hub central configuration and Inspector, for every account;
- both organisation analyzers;
- the Config recorder, deployed to every account through a StackSet, and the aggregator;
- the alert routing.

**Check:** each address in `alert_emails` receives an AWS *Subscription Confirmation* email. Confirm each one; until then, nothing reaches it. Security Hub's first organisation-wide scores arrive within a day.

**9.2 Guardrails, on the test OU first.** Approve **`infra-organization`**. Because `policy_targets` names your test OU, the service control policies, the RCP and the EC2 policy attach there only. Watch the test accounts for a week, and look for two things:

- CloudTrail events whose `errorCode` is `AccessDenied` and whose message names an SCP or RCP: something a team relies on is now refused;
- Access Analyzer's external-access findings: what is shared outside the organisation today, which the data perimeter would cut.

Resolve each one, either by changing the workload or by recording a reviewed exception (README §7). Then remove `policy_targets` in a pull request, so the policies attach to the organisation's root.

---

## 10. The GitHub organisation's floor

### 10.1 The central security workflow: what it must be

The `github` root requires, on every repository's default branch, a workflow from a central repository, `.github/workflows/security.yml` by default. GitHub sets rules for such a workflow (GitHub Docs, "Troubleshooting rules"):

- **It cannot run CodeQL** (`init`, `analyze`), not even through a reusable workflow it calls. CodeQL runs per repository, through the default setup chosen in §5, and the ruleset's code-scanning rule blocks merges on its results.
- **It must be reachable**: in a private repository, open *Settings → Actions → General → Access* and choose **Accessible from repositories in the organization**.
- **Its visibility must match** the repositories it runs on: a private workflow runs on private repositories only.

**This catalogue does not ship that file.** Build it from the pipeline's stages, without CodeQL. The pipeline README's [organisation prerequisites](../../../pipelines/devsecops/enterprise/README.md#10-organisation-prerequisites), item 11, describes the move: the reusable workflows go to the central repository and are called by full path and commit. Test it on one repository first. **Do not apply the `github` root before the file exists**: every merge in the organisation would wait for a workflow that cannot run.

```bash
gh repo create "$ORG/security-workflows" --private
gh api "repos/$ORG/security-workflows" --jq .id   # → github/terraform.tfvars, required_workflow.repository_id
```

### 10.2 Apply the floor

In `github/terraform.tfvars`, set `required_workflow.repository_id` and list in `excluded_repositories` the repositories the floor does not govern: at least `security-baseline` (Terraform is not a CodeQL language, and its own ruleset governs it). Delete the `# EXAMPLE` comments. Open a pull request, merge it, and approve **`infra-github`**.

**Check:**

```bash
gh api "orgs/$ORG/rulesets" --jq '.[].name'
```

It lists `security-baseline`. *Organisation Settings → Actions → General* shows "Allow select actions", with the allow-list and **Require actions to be pinned to a full-length commit SHA**.

The allow-list's default admits every outside action that the pipeline and this stack use. A test in this portfolio keeps that list in step with the workflows. A team that needs another action adds its `owner/repo@*` through a pull request (README §7).

---

## 11. The pipeline in an application repository

**11.1 Copy it**, into a repository with a Node.js service and a `Dockerfile` at its root. The [starter service](../../../starters/node-service/README.md) with the DevSecOps · Scale-up Dockerfile is a working example.

```bash
P=../portfolio/catalog/pipelines/devsecops/enterprise
cp -R "$P/.github" "$P/.zap" "$P/deploy" "$P/policy" .
cp "$P/.gitleaks.toml" "$P/.grype.yaml" "$P/.trivyignore.yaml" "$P/osv-scanner.toml" .
```

In `devsecops.yml`, set `codeql-matrix` to your languages. Then push through a pull request: the floor now applies to this repository too.

**11.2 The DAST environment.** On trusted events, the pipeline deploys the exact image it signed into a temporary namespace of a **DAST cluster**, then scans it with ZAP. Trusted events are pushes to `main`, and pull requests from branches of the same repository. `security-gate` requires that stage on those events. **No stack in this pair creates that cluster.** Use a dedicated test cluster, never production, and give the pipeline:

| Name | Kind | Value |
|---|---|---|
| `dast` | Environment of the application repository | Deployment branches: `main`, `gh-readonly-queue/*`, and pull-request refs as your policy allows |
| `AWS_REGION` | Variable of `dast` | The cluster's region |
| `DAST_AWS_ROLE_ARN` | Variable of `dast` | A role trusting `repo:<org>/<repo>:environment:dast` through GitHub OIDC. The pipeline README gives the [trust policy and the Kubernetes rights it needs](../../../pipelines/devsecops/enterprise/README.md#aws-iam-trust-policy-for-the-dast-role) |
| `DAST_EKS_CLUSTER` | Variable of `dast` | The cluster's name |
| `DAST_AUTH_HEADER_VALUE` | Secret, optional | `Bearer <token>` of a dedicated test principal, for authenticated scans |

```bash
APP_REPO="$ORG/my-service"
gh api -X PUT "repos/$APP_REPO/environments/dast" -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
gh api -X POST "repos/$APP_REPO/environments/dast/deployment-branch-policies" -f name=main -f type=branch
gh variable set AWS_REGION        --env dast --repo "$APP_REPO" --body "$REGION"
gh variable set DAST_AWS_ROLE_ARN --env dast --repo "$APP_REPO" --body "arn:aws:iam::<account>:role/<dast-role>"
gh variable set DAST_EKS_CLUSTER  --env dast --repo "$APP_REPO" --body "<cluster-name>"
```

Until the cluster exists, follow phase 0 of the pipeline's [rollout](../../../pipelines/devsecops/enterprise/README.md#11-rollout-sequence): every job runs and reports, and the repository's own ruleset does not yet require `security-gate`.

**Check:** on a pull request from a branch, *Actions → devsecops* shows `Secrets`, `SAST`, `SCA`, `Container`, `Publish` and `DAST`, then `security-gate`. On `main`, the image appears under *Packages*, signed.

---

## 12. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| Bootstrap: `AccessDenied` assuming `OrganizationAccountAccessRole` | The account was invited, not created by Organizations | Create an admin role there; set `admin_role_name` |
| Bootstrap removed a trusted service | It was missing from `extra_service_access_principals` | Add it; apply the bootstrap again |
| Apply job: **No example values left** | That root still has a `# EXAMPLE` comment or `@ORG/` | Expected for `security` and `github` until §8.3 and §10 |
| `security` apply: KMS errors on the archive | Wrong `log_key_id` | §8.3: the ID after `key/` in the log archive's `log_key_arn` |
| A team reports `AccessDenied` after §9.2 | An SCP or RCP refuses what they do | That is why the test OU comes first. Read the CloudTrail event, then change the workload or record a reviewed exception |
| A run fails: an action "is not allowed" | It is not in `allowed_action_patterns` | Add its `owner/repo@*` through a pull request |
| A central workflow run fails to start, naming CodeQL | The required workflow calls `codeql-action/init` or `analyze` | Remove them; CodeQL runs through default setup (§10.1) |
| `security-gate` fails at `DAST` | No DAST cluster, or a wrong `dast` environment | §11.2 |
| Every merge in the organisation waits | The `github` root was applied before the central workflow existed | §10.1. Add the workflow, or exclude the affected repositories until it exists |

---

## 13. Tear it down

1. **GitHub floor.** In the `github` root, `terraform destroy`, applied through the writer App or by an owner, removes the ruleset and restores the Actions settings it changed.
2. **Guardrails.** Detach and delete the policies by running `terraform destroy` on `organization`, as an administrator. Detach them first if workloads depend on their absence.
3. **Detection.** Running `terraform destroy` on `security` disables the organisation-wide services. Their bills stop.
4. **The archive.** Logs under a `COMPLIANCE` lock **cannot be deleted by anyone until they expire**, the root user included. Logs under `GOVERNANCE` can be released by an administrator with `s3:BypassGovernanceRetention`, which no Terraform role has. The archive account stays until then; that is the control.
5. **Bootstrap.** Undo the second apply (`log_archive_ready = false`), then remove the delegations, the roles and the state, by hand, as an administrator. The README's §3.1 lists each one.
6. **GitHub.** Delete the two Apps.

---

## Appendix: every variable and secret

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `ACCOUNTS` | Variable, security repository | Bootstrap (§6.4) | Management, security and log-archive IDs (JSON) | `_root.yml`, every root |
| `ORGANIZATION_ID` | Variable, security repository | Bootstrap | `o-…` | `_root.yml` |
| `AWS_REGION` | Variable, security repository | Bootstrap | Your region | `_root.yml` |
| `TF_STATE_BUCKET` | Variable, security repository | Bootstrap | `tfstate-security-<security-id>` | `_root.yml`, `init` |
| `TF_PLAN_ROLE_ARN` | Variable, security repository | Bootstrap | The plan role in the security account | `_root.yml`, plans |
| `TF_APPLY_ROLE_ARN` | Variable, each `infra-*` environment | Bootstrap | That scope's apply role | `_root.yml`, applies |
| `GH_PLAN_APP_CLIENT_ID` | Variable, security repository | Bootstrap, from `github_apps` | `security-reader`'s client ID | `_root.yml`, plans |
| `GH_APPLY_APP_CLIENT_ID` | Variable, security repository | Bootstrap, from `github_apps` | `security-writer`'s client ID | `_root.yml`, the `github` apply |
| `GH_PLAN_APP_KEY` | **Secret**, security repository | You (§7) | `security-reader`'s private key | `terraform.yml` → `_root.yml` |
| `GH_APPLY_APP_KEY` | **Secret**, `infra-github` environment | You (§7) | `security-writer`'s private key | `terraform.yml` → `_root.yml` |
| `AWS_REGION` | Variable, application repository's `dast` environment | You (§11.2) | The DAST cluster's region | `_dast.yml`, `security-nightly.yml` |
| `DAST_AWS_ROLE_ARN` | Variable, `dast` environment | You (§11.2) | The DAST role | `_dast.yml`, `security-nightly.yml` |
| `DAST_EKS_CLUSTER` | Variable, `dast` environment | You (§11.2) | The DAST cluster | `_dast.yml`, `security-nightly.yml` |
| `DAST_AUTH_HEADER_VALUE` | **Secret**, optional, application repository | You (§11.2) | `Bearer <token>` of a test principal | `devsecops.yml` → `_dast.yml` |
| `GITHUB_TOKEN` | Workflow token, application repository | GitHub, per run | — | Publishing and signing the image; the nightly janitor. Never stored |
| `GITHUB_TOKEN` | Your shell only (§6.4, §8.2) | You | `gh auth token` | The bootstrap's GitHub provider |
