# Tutorial · DevSecOps · Startup: security scans on every change, and a secured AWS account, as code

**What you will have at the end.** One GitHub repository, either yours or a new one, with two workflows:

- `security.yml` scans every change for leaked secrets, risky code, vulnerable dependencies and misconfigured infrastructure. It fails the `security-gate` check when it finds something new.
- `terraform.yml` applies a security baseline to one AWS account:
  - an audit trail of every action, in every region;
  - GuardDuty threat detection and Access Analyzer;
  - account-wide blocks on public sharing, and safer defaults for disks and instances;
  - a monthly budget alert;
  - an email to you when GuardDuty finds something serious or someone uses the account's root login.

`main` accepts only pull requests whose `security-gate` and `terraform-ok` checks pass. No AWS key is stored in GitHub, and this example needs no GitHub secret at all.

**What this tutorial adds to the README files.** The [pipeline README](../../../pipelines/devsecops/startup/README.md) and the [infrastructure README](./README.md) explain what each scanner and each control does and why. This page gives the order to do things in, the command that produces every value, and how to check each step. Where the pipeline README's "One-time setup" asks for clicks (Dependabot, the ruleset), follow this page instead: the bootstrap writes those settings.

**Time and cost.** About an hour. The scanners run on GitHub's runners, within the free minutes of most plans. In AWS:

- GuardDuty is billed by the volume of events it analyses (a 30-day free trial applies to new accounts);
- each KMS key costs about a dollar a month, and this stack creates two;
- the trail's storage grows with activity.

For a small account, expect a few dollars to a few tens of dollars a month. Section 11 removes everything.

**Who does what.** One person can do all of it:

| Role | Needed for | Rights |
|---|---|---|
| AWS administrator | §4–§6 | `AdministratorAccess` on the account (the bootstrap creates IAM roles and the OIDC trust) |
| GitHub repository administrator | §2, §6, §7 | **Admin** on the repository (the bootstrap writes its ruleset, environment and variables) |
| Security contact | §3, §8 | Receives the alerts. Their email address must be able to confirm a subscription |

### Words used on this page

| Term | What it means here |
|---|---|
| CLI (command-line interface) | A program you run in a terminal: `aws`, `gh`, `terraform`. |
| CI (continuous integration) | Checking every change automatically: here, GitHub Actions workflows. |
| AWS (Amazon Web Services), IAM (identity and access management) | Amazon's cloud, and its permissions: which identity may do what, on which resource. |
| SSO (single sign-on), STS (Security Token Service) | You sign in to the AWS CLI through IAM Identity Center's SSO; STS issues one-hour credentials, to you and to the workflow. |
| OIDC (OpenID Connect) | GitHub gives each run a short-lived OIDC token that names its repository and branch. AWS accepts it instead of a key. |
| ARN (Amazon Resource Name) | The full name of an AWS resource, such as `arn:aws:iam::123456789012:role/terraform/terraform-plan`. |
| TLS (Transport Layer Security) | Encryption of data in transit; the state bucket refuses requests without it. |
| KMS (Key Management Service), SNS (Simple Notification Service) | AWS's encryption keys; and the topic that emails the alerts. |
| OSV (Open Source Vulnerabilities) | The public database of known vulnerabilities in open-source packages that OSV-Scanner checks your lock files against. |
| SAST (static application security testing) | Reading source code for risky patterns without running it: here, Semgrep. |
| IaC (infrastructure as code) | Infrastructure described in files, such as Terraform or Dockerfiles, so it can be reviewed and scanned like code. |
| Repository variable, environment, ruleset | Non-secret settings, read as `vars.NAME`; a named gate (here `infrastructure`) that only `main` may use; GitHub's rules on `main`. |
| Terraform state, bootstrap | Terraform's record of what it manages, kept in an S3 (Simple Storage Service) bucket; the root an administrator applies by hand. |
| JSON (JavaScript object notation) | The text format of `gh api`, read here with `jq`. |

---

## 1. Before you start

**Accounts.** A GitHub account; an AWS account where you can sign in as an administrator, on the **paid plan**. A new account starts on the free plan, which leaves out services that could use up its credits: GuardDuty refuses every call there with `SubscriptionRequiredException`, even a read. Upgrade it in *Billing and Cost Management*; remaining credits apply to the bills. Check: `aws freetier get-account-plan-state --region us-east-1 --query accountPlanType` prints `PAID`. See [AWS account plans](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html).

**GitHub plan.** §2 creates a **private** repository. In a private repository, the `infrastructure` environment with its `main`-only rule and the `main` ruleset, which the bootstrap writes in §6, need GitHub Pro, Team or Enterprise: GitHub Free offers them in public repositories only. **Required reviewers** on an environment, an option this tutorial mentions, need a public repository unless you have GitHub Enterprise Cloud. On GitHub Free, create the repository with `--public` instead of `--private`: anyone can then read the code, but nothing secret is stored in it, because the workflows sign in to AWS through OIDC. See [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) and [managing environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

**Tools**, on your machine. Run each line's check:

| Tool | Version | Install | Check |
|---|---|---|---|
| Git | any recent | [git-scm.com](https://git-scm.com/downloads) | `git --version` |
| GitHub CLI (`gh`) | 2.80 or later | [cli.github.com](https://cli.github.com/) | `gh --version` |
| AWS CLI | version 2 | [AWS CLI install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | `aws --version` |
| Terraform | 1.17.x (the workflow pins 1.17.3) | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) | `terraform version` |
| `jq` | 1.7 or later | [jqlang.org](https://jqlang.org/download/) | `jq --version` |

---

## 2. Choose the repository and put the files in it

The scanners need no particular layout: they scan whatever code is in the repository. Use **your application's repository**, so its code is scanned too. Or create a new one:

```bash
gh auth login
gh repo create my-org/my-service --private --clone && cd my-service && git branch -M main
```

**Turn GitHub Actions off** until §7. The Terraform workflow needs variables that the bootstrap writes, and a run before then would fail:

```bash
REPO=my-org/my-service
gh api -X PUT "repos/$REPO/actions/permissions" -F enabled=false
```

**Copy the files.** Clone this portfolio next to your repository (read-only), then copy:

```bash
git clone --depth 1 https://github.com/cyberpunk042/portfolio.git ../portfolio
P=../portfolio/catalog
mkdir -p .github/workflows scripts
cp "$P/pipelines/devsecops/startup/.github/workflows/security.yml" .github/workflows/
cp "$P/pipelines/devsecops/startup/scripts/osv-new-vulns.sh" scripts/
cp "$P/pipelines/devsecops/startup/.gitleaks.toml" .
cp "$P/infrastructure/devsecops/startup/.github/workflows/terraform.yml" .github/workflows/
cp -R "$P/infrastructure/devsecops/startup/infra" .
```

If your repository already has a `.github/dependabot.yml`, merge the pipeline's entries into it. Otherwise copy it as is:

```bash
cp "$P/pipelines/devsecops/startup/.github/dependabot.yml" .github/
```

Then edit it, in two ways:

- **The `npm` entry is a placeholder.** Replace `npm` with the ecosystems your repository uses (`pip`, `gomod`, `maven`…), one entry each. With none, delete the entry: Dependabot fails it every week with `dependency_file_not_found` otherwise.
- **Add the Terraform providers of `infra/`**, so their upgrades arrive as pull requests, each with its plan:

  ```yaml
    - package-ecosystem: terraform
      directories: ["/infra", "/infra/bootstrap"]
      schedule: { interval: weekly, day: monday }
      cooldown: { default-days: 7 }
      groups:
        providers: { patterns: ["*"] }
  ```

**Check:** *Insights → Dependency graph → Dependabot* lists one job per entry after the push in §6.2, and none of them failed.

---

## 3. Collect your values

```bash
cat > ~/devsecops-startup.env <<'EOF'
export AWS_PROFILE="admin"                    # §4
export REGION="ca-central-1"                  # where the trail, GuardDuty and the bucket live
export REPO="my-org/my-service"
EOF
source ~/devsecops-startup.env
```

| Value | What it is | How to get it | Goes to |
|---|---|---|---|
| Account ID | The account being secured | `aws sts get-caller-identity --query Account --output text` (§4) | Bootstrap input `account_id`; variable `AWS_ACCOUNT_ID` |
| `REGION` | The home region of the baseline | Your choice | Bootstrap input `region`; variable `AWS_REGION` |
| State bucket | Where Terraform keeps its state | `tfstate-<account-id>`, created in §5 | Bootstrap input `state_bucket`; variable `TF_STATE_BUCKET` |
| Repository numeric IDs | What AWS trusts. A repository name can be registered again by someone else; its ID cannot be reused | `gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'` | Bootstrap input `repository` |
| Alert addresses | Who receives GuardDuty and root-login alerts | Your security team's mailbox | `alert_emails` in `infra/terraform.tfvars` |
| Security contact | Whom AWS contacts about a security issue in your account | Name, title, email, phone | `security_contact` in `infra/terraform.tfvars` |
| Monthly budget | The spend, in United States dollars, that should send an alert | Your normal monthly bill plus a margin | `monthly_budget_usd` in `infra/terraform.tfvars` |
| Approvals | Reviews needed to merge to `main` | `1` by default; `0` if you work alone | Bootstrap input `required_approvals` |

**Secrets: none.** The Terraform workflow signs in to AWS with OIDC, and the scanners need no token beyond the workflow's own.

---

## 4. Sign in to AWS

Use short-lived credentials, never access keys kept on disk. Which command depends on how your account is organised.

**A new, standalone account** (no AWS Organizations): sign in with your console identity. AWS CLI 2.32 or later turns a console sign-in into short-lived credentials. The IAM user needs the AWS-managed policy `SignInLocalDevelopmentAccess` next to its administrator rights.

```bash
aws login --profile admin            # opens the browser; add --remote on a machine without one
aws sts get-caller-identity          # Check: your account ID
```

**An account in an organization with IAM Identity Center:**

```bash
aws configure sso --profile admin   # once: start URL, region, the account, an administrator permission set
aws sso login --profile admin
aws sts get-caller-identity          # Check: your account ID
```

Why not Identity Center everywhere: in a standalone account it can only create an *account instance*, which signs people in to applications, not to AWS accounts. Signing in to accounts needs an *organization instance*, so AWS Organizations, and creating an organization moves an account on the free plan to the paid plan. See [`aws login`](https://docs.aws.amazon.com/signin/latest/userguide/command-line-sign-in.html) and [Identity Center instances](https://docs.aws.amazon.com/singlesignon/latest/userguide/identity-center-instances.html).

---

## 5. Create the state bucket

```bash
export ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
export BUCKET="tfstate-${ACCOUNT_ID}"
printf 'export ACCOUNT_ID="%s"\nexport BUCKET="%s"\n' "$ACCOUNT_ID" "$BUCKET" >> ~/devsecops-startup.env
aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
  --create-bucket-configuration LocationConstraint="$REGION"
```

In `us-east-1`, leave out `--create-bucket-configuration`. Leave every other setting alone: the bootstrap adopts the bucket and applies encryption, versioning, the public-access block and a TLS-only policy itself.

**Check:**

```bash
aws s3api head-bucket --bucket "$BUCKET"
```

It returns without an error.

---

## 6. Fill in the settings and apply the bootstrap

**6.1 The baseline's settings**, in `infra/terraform.tfvars`. Each line ending in `# EXAMPLE` is a placeholder. Replace the value, then delete the comment. The apply job refuses to run while one is left:

| Setting | Example | Yours |
|---|---|---|
| `alert_emails` | `["security@example.com"]` | One or more addresses |
| `security_contact.email`, `.phone` | `security@example.com`, `+1-555-0100` | Your security contact; `name` and `title` too |
| `monthly_budget_usd` | `200` | Your threshold |

This file is committed. In a **public** repository, the emails, name, title and phone number above become public, and stay in the Git history. Use a role address (`security@…`) and a switchboard number rather than a person's own, or keep the repository private.

**Check:**

```bash
grep -n '# EXAMPLE' infra/terraform.tfvars
```

It prints nothing.

**6.2 Push**, before the bootstrap turns on the ruleset, which from then on accepts changes to `main` only through pull requests:

```bash
git add -A
git commit -m "Security pipeline and AWS account baseline"
git push -u origin main
```

**6.3 The bootstrap's inputs.** Copy the example, then fill it in:

```bash
cp infra/bootstrap/terraform.tfvars.example infra/bootstrap/terraform.tfvars
gh api "repos/$REPO" --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'
```

In `infra/bootstrap/terraform.tfvars`:

- set `account_id`, `region` and `state_bucket`;
- paste the four values the second command printed into `repository`;
- if you work alone, uncomment `required_approvals = 0`;
- to require named reviewers on every apply, uncomment `infrastructure_reviewers` (reviewers need a public repository, or GitHub Enterprise Cloud: see §1).

This file is ignored by Git. It holds identifiers, not secrets, but sharing them is your choice.

**6.4 Apply.** The bootstrap creates:

- the OIDC trust;
- `terraform-plan`, which only reads, and `terraform-apply`, which may change only the baseline's services and cannot create any user, role or policy;
- on the repository: Dependabot alerts and security updates, the `infrastructure` environment, the workflow's variables, and the `main` ruleset.

```bash
terraform -chdir=infra/bootstrap init -backend-config="bucket=${BUCKET}" -backend-config="region=${REGION}"
GITHUB_TOKEN="$(gh auth token)" terraform -chdir=infra/bootstrap apply
```

Read the plan, then type `yes`.

**Check:**

```bash
gh variable list --repo "$REPO"
```

It lists `AWS_ACCOUNT_ID`, `AWS_REGION`, `TF_PLAN_ROLE_ARN` and `TF_STATE_BUCKET`. *Settings → Environments → infrastructure* has `TF_APPLY_ROLE_ARN` and the branch rule `main`. *Settings → Rules* shows the `main` ruleset, requiring `security-gate` and `terraform-ok`.

---

## 7. Turn on Actions and run both workflows

```bash
gh api -X PUT "repos/$REPO/actions/permissions" -F enabled=true
gh workflow run security.yml  --repo "$REPO" --ref main
gh workflow run terraform.yml --repo "$REPO" --ref main
```

**`security`**: the Gitleaks, Semgrep, OSV-Scanner and Trivy jobs, then `security-gate`. The job summaries list what was found. Treat that list as your security backlog, and use the pipeline README's [Operating it](../../../pipelines/devsecops/startup/README.md#7-operating-it) table for each kind of finding.

**`terraform`**: a manual run counts as a change, so it checks the code (format, validate, tests, TFLint, Trivy), then applies the baseline through the `infrastructure` environment. If you set reviewers, they approve it first.

**Check:**

```bash
aws cloudtrail get-trail-status --name account-trail --query IsLogging
aws guardduty list-detectors --region "$REGION"
```

The first prints `true`; the second prints one detector ID.

---

## 8. Confirm the alert subscriptions

Each address in `alert_emails` receives an email from AWS Notifications titled *AWS Notification - Subscription Confirmation*. Open it and confirm. **Until an address confirms, no alert reaches it.**

**Check:**

```bash
aws sns list-subscriptions --query "Subscriptions[?contains(TopicArn, 'security-alerts')].[Endpoint,SubscriptionArn]" --output table
```

Each confirmed address shows a full ARN; an unconfirmed one shows `PendingConfirmation`.

**Send yourself a test finding.** GuardDuty can generate sample findings, and they are marked as samples:

```bash
aws guardduty create-sample-findings --detector-id "$(aws guardduty list-detectors --query 'DetectorIds[0]' --output text)" \
  --finding-types "UnauthorizedAccess:IAMUser/InstanceCredentialExfiltration.OutsideAWS"
```

That type is high severity. GuardDuty publishes findings to EventBridge within about five minutes for new findings, and the alert email follows.

---

## 9. Working with it from now on

- **Every change is a pull request.** `security-gate` must pass. `terraform-ok` passes at once when `infra/` did not change; when it did, the plan appears in the job summary.
- **Merging** a change to `infra/` applies it.
- **Changing the guardrails**, such as the roles, the ruleset, approvals or reviewers, means editing `infra/bootstrap/` through a pull request. An administrator then re-applies it as in §6.4. CI checks it but never applies it.
- **Every Monday** the security workflow runs again, to catch new advisories for dependencies that did not change.

---

## 10. When something fails

| Symptom | Cause | Fix |
|---|---|---|
| Bootstrap: the GitHub provider answers 401 or 403 | `GITHUB_TOKEN` is missing, or is not a repository administrator's | `GITHUB_TOKEN="$(gh auth token)"` as an admin |
| Bootstrap: the bucket `import` fails | The bucket name or region differs from §5 | Use the same values in `terraform.tfvars` and `init` |
| `git push` to `main` refused | The ruleset: pull requests only, after §6.4 | By design. Open a pull request |
| Apply job: **No example values left** fails | A `# EXAMPLE` comment remains in `infra/terraform.tfvars` | §6.1, through a pull request |
| `plan` or `apply`: `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Wrong repository IDs in the bootstrap, or a repository created before 2026-07-15 that uses the legacy subject format | Re-apply the bootstrap with the right `repository`, or set `subject_format = "legacy"` |
| `apply`: `AccessDenied` on a resource | The change touches a service or a name outside the apply role's policy | By design. Extend `local.baseline_statements` in the bootstrap through a reviewed change, then re-apply it |
| `security-gate` fails on a secret | Gitleaks found a credential | Rotate the credential first, then remove it. Removing the line alone does not make the credential safe |
| No alert email | The subscription was not confirmed | §8 |

---

## 11. Tear it down

1. **The baseline.** Three of its resources are protected on purpose (`prevent_destroy`): the trail bucket, which holds the audit log; the access-log bucket, which records who read it; and the baseline key, without which that log cannot be read. Take them out of Terraform's hands first, then destroy the rest, from your machine as the administrator:

   ```bash
   terraform -chdir=infra init -backend-config="bucket=${BUCKET}" -backend-config="region=${REGION}"
   terraform -chdir=infra state rm aws_s3_bucket.trail aws_s3_bucket.access_logs aws_kms_key.baseline
   TF_VAR_account_id="$ACCOUNT_ID" TF_VAR_region="$REGION" terraform -chdir=infra destroy
   ```

   The plan should only destroy: `0 to add, 0 to change`. It removes the alias `alias/security-baseline`, but not the key it pointed to. So three things remain: the buckets `cloudtrail-<account-id>` and `s3-access-logs-<account-id>`, and the key whose description starts with "Security baseline". Keep them for as long as your retention rules require. Then:

   - empty each bucket, every version included (versioning was on), and delete it;
   - schedule the key for deletion. Find it with `aws kms list-keys` and `aws kms describe-key`, or in the KMS console under *Customer managed keys*. AWS waits at least 7 days, 30 by default, and you can cancel during that time.
2. **The bootstrap.** The state bucket and its key are protected (`prevent_destroy`), and you remove them by hand:
   - empty the bucket, every version included, then delete it;
   - in IAM, delete the `terraform-plan` and `terraform-apply` roles and the GitHub OIDC provider;
   - schedule the KMS key for deletion.
3. **GitHub.** *Settings → Rules*: delete the `main` ruleset. Then delete the `infrastructure` environment and the variables, or the repository itself.

---

## Appendix: every variable and secret

| Name | Kind | Set by | Value | Read by |
|---|---|---|---|---|
| `AWS_ACCOUNT_ID` | Repository variable | Bootstrap (§6.4) | Your account ID | `terraform.yml`, `TF_VAR_account_id` |
| `AWS_REGION` | Repository variable | Bootstrap | Your region | `terraform.yml`, sign-in and `TF_VAR_region` |
| `TF_STATE_BUCKET` | Repository variable | Bootstrap | `tfstate-<account-id>` | `terraform.yml`, `init` |
| `TF_PLAN_ROLE_ARN` | Repository variable | Bootstrap | `arn:aws:iam::<account>:role/terraform/terraform-plan` | `terraform.yml`, pull-request plans |
| `TF_APPLY_ROLE_ARN` | Variable of the `infrastructure` environment | Bootstrap | `…:role/terraform/terraform-apply` | `terraform.yml`, applies on `main` |
| `alert_emails`, `security_contact`, `monthly_budget_usd` | Terraform settings, `infra/terraform.tfvars` | You (§6.1) | Addresses, contact, threshold | The baseline |
| `GITHUB_TOKEN` | Your shell only, §6.4 | You | `gh auth token` | The bootstrap's GitHub provider. Never stored |
| — | Secret | — | None: OIDC for AWS; the scanners use the workflow's own token | — |
