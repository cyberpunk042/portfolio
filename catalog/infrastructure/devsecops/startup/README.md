# DevSecOps · Startup — an AWS account security baseline and the GitHub settings that guard it, as code

**What this is.** The Terraform code that gives one AWS account the security basics a small company should have from day one, and writes the [DevSecOps · Startup pipeline](../../../pipelines/devsecops/startup/README.md)'s GitHub settings as code. The pipeline checks the code; this stack protects the account the code runs in and the repository it lives in.

**The problem it solves.** A new AWS account records nothing by default and tells nobody when something goes wrong. Small teams find out about a leaked key, a public bucket or someone using the account's master (root) login from the bill or from a customer. The pipeline's GitHub protections, set by clicking, can be switched off by clicking. And the pipeline that applies this Terraform could itself become the way in, if it were allowed to do anything.

**How it works**, in three steps:

1. **An administrator runs the bootstrap once.** It sets up the encrypted state storage and the trust between GitHub and AWS. It creates two roles: a read-only one for pull requests, and one for `main` that may touch only the security services below. That second role cannot create any user, role or policy. The bootstrap also writes the GitHub settings: Dependabot alerts and fixes, and a rule on `main` requiring a reviewed pull request with the `security-gate` and `terraform-ok` checks.
2. **The pipeline applies the baseline.** Pull requests get a read-only plan; `main` applies, through a GitHub environment. The baseline is:
   - an audit trail of every action, in every region;
   - GuardDuty threat detection, and a list of everything shared outside the account;
   - account-wide blocks on public sharing;
   - encrypted disks and safer instance settings by default;
   - a monthly spending alert.
3. **Serious findings reach a person.** A GuardDuty finding of high severity, or any use of the root login, is emailed to the alert addresses you list. GuardDuty publishes findings every 15 minutes.

**What you need:** one AWS account, an administrator for the bootstrap, one or more email addresses for alerts, and the setup in §6. **What you get:** a record of every action in the account, an alert when root is used or a serious threat is detected, no way to share data publicly by accident, and a pipeline that cannot grant itself new powers.

The infrastructure behind the [DevSecOps · Startup pipeline](../../../pipelines/devsecops/startup/README.md). That pipeline scans the code; this stack secures the place the code runs and the repository it lives in. It does three things:

- Turns on the AWS controls a small company should have from day one: an audit trail, threat detection, external-access analysis, alerting, public-sharing blocks, secure compute defaults, a spend signal.
- Turns the pipeline's manual GitHub steps into code: Dependabot, and a ruleset that requires `security-gate`.
- Applies its own changes keylessly: the pipeline plans on pull requests and applies on `main`.

> **Status: executed.** Applied to a new standalone AWS account on 2026-12-21 by following the [tutorial](./TUTORIAL.md): the bootstrap by hand, this stack by its workflow through OIDC, a sample GuardDuty finding followed to the inbox, and a read of the trail found in the access logs. The run, its logs and the ten things it found are in [cyberpunk042/devsecops-startup-demo](https://github.com/cyberpunk042/devsecops-startup-demo). Every change is still checked:
> - formatted, and validated against the real `hashicorp/aws` 6.75 and `integrations/github` 6.13 schemas;
> - linted with TFLint;
> - scanned with Trivy and Checkov;
> - unit-tested with `terraform test` against mock providers, and the tests were themselves checked against nine deliberate regressions ([§10](#10-validation-and-known-limitations)).


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your organisation | §1, then §9 |
| See what gets created, and who applies it | §2 |
| Understand each resource and why it is configured that way | §3 |
| Know what it protects against, and what risks remain | §4 |
| Lay out your repository | §5 |
| Set it up, step by step | §6 |
| Set it up in your accounts, in order, with every value and the command that gives it | [The tutorial](./TUTORIAL.md) |
| Change it, upgrade it, recover it | §7 |
| Know why it is built this way and not another | §8 |
| Know what was tested, and what was not | §10 |

### Words used on this page

| Term | What it means here |
|---|---|
| IaC (infrastructure as code), Terraform | Describing cloud resources in files that are reviewed, versioned and applied by a tool. Terraform is that tool: it compares the files with what exists and makes the difference. |
| Plan, apply | `terraform plan` shows what would change without changing anything; `terraform apply` makes the change. Here, pull requests get a plan and only `main` applies. |
| State, state bucket | Terraform's record of what it created, stored in a cloud storage bucket so every run sees the same picture. Losing it means Terraform no longer knows what it owns. |
| Root (root module) | A folder Terraform is run in, with its own state. Separate roots can be applied by different people, at different times, with different permissions. |
| Bootstrap | The root an administrator applies once by hand: it creates what CI needs before CI can run Terraform itself, such as the identities CI uses. |
| Provider, lock file | A provider is the Terraform plugin for one platform (Google Cloud, AWS, GitHub). The lock file `.terraform.lock.hcl` records their exact versions and checksums. |
| `terraform test`, mock provider | Terraform's built-in unit tests. A mock provider answers instead of the real cloud, so the tests run without an account. |
| TFLint, Trivy | Checks run on the Terraform files: TFLint for mistakes and conventions, Trivy for insecure settings. |
| CI (continuous integration) | Checking every change automatically as soon as it is proposed; here, the workflow that plans and applies this Terraform. |
| Pull request (PR) | A proposed change to `main`, reviewed and checked before it is merged. |
| OIDC (OpenID Connect) | The standard GitHub uses to give each run a signed, short-lived token saying which repository and branch it comes from. The cloud exchanges it for temporary credentials, so no key is stored. |
| Checkov | A second scanner for insecure settings, run next to Trivy; each catches things the other misses. |
| AWS (Amazon Web Services), root user | Amazon's cloud. The root user is the account's master login, with every power; it should almost never be used. |
| IAM (Identity and Access Management) role, ARN (Amazon Resource Name; plural ARNs) | A role is an identity with fixed permissions that a trusted party assumes for a short time. An ARN is the unique name of an AWS resource. |
| Service-linked role | A role AWS creates for one of its own services (here GuardDuty and Access Analyzer). The only IAM write the apply role is allowed. |
| SCP (service control policy; plural SCPs) | An organisation-wide limit on what accounts may do. Not used here (one account); it arrives at a later tier. |
| CloudTrail | AWS's audit trail: a record of every API call, kept in a bucket with tamper detection. |
| GuardDuty, finding | AWS's threat detection service; a finding is one suspicious event, scored by severity (7 and above is High). |
| AI (artificial intelligence) Protection, AI Analyst | Two GuardDuty plans: one watches calls to Amazon Bedrock and SageMaker models, the other writes investigations of findings (a preview). |
| IAM Access Analyzer | A free service that lists every resource shared with someone outside the account. |
| EventBridge, SNS (Simple Notification Service) | EventBridge routes events by rules; SNS sends them on, here by email. |
| KMS (Key Management Service), SSE (server-side encryption) | KMS holds encryption keys; SSE-KMS encrypts stored data with one of them, SSE-S3 with a key S3 manages. |
| S3 (Simple Storage Service), EBS (Elastic Block Store) | S3 stores files (buckets); EBS provides the disks of virtual machines. |
| EC2 (Elastic Compute Cloud), AMIs (Amazon Machine Images), ECS (Elastic Container Service), EKS (Elastic Kubernetes Service), RDS (Relational Database Service) | AWS's virtual machines and their images, its two container services, and its managed databases. GuardDuty protections for them are listed in §3.2. |
| IMDSv2 (Instance Metadata Service version 2), SSRF (server-side request forgery) | IMDSv2 protects the credentials a virtual machine can read about itself; it closes the SSRF attack, where a web application is tricked into fetching them for an attacker. |
| TLS (Transport Layer Security) | The encryption on a connection; the buckets refuse anything without it. |
| SIEM (security information and event management) | A paid tool that collects and correlates security logs; not needed at this size. |
| Dependabot, ruleset, GitHub environment | Dependabot alerts on vulnerable libraries and opens fixes. A ruleset is the set of rules on `main`. The `infrastructure` environment is the gate the apply job must pass. |
| ACLs (access control lists) | An older per-object S3 permission system, disabled by bucket-owner-enforced ownership. |
| SOC (System and Organization Controls) 2, ISO (International Organization for Standardization) 27001 | Security audits a growing company meets next; the next tier collects their evidence. |

## 1. Who this is for

| Aspect | Detail |
|---|---|
| Team | 1–15 engineers, nobody dedicated to security |
| Cloud | One AWS account, no AWS Organizations yet |
| Repository | One: the application, its pipelines (`security.yml`, `terraform.yml`) and this code (`infra/`) |
| Wants | To know if root is used, a credential leaks or something is shared publicly, without paying for a security team or a SIEM; settings that cannot be silently changed in the console |
| Does not need yet | Security Hub and compliance standards, AWS Config, several accounts, policies over the whole organisation |

## 2. Infrastructure at a glance

```mermaid
flowchart LR
  subgraph GitHub["GitHub repository"]
    sec["security.yml<br/>security-gate"]
    tf["terraform.yml<br/>terraform-ok"]
    rs["Ruleset on main<br/>PR + both checks"]
    env["Environment<br/>infrastructure"]
  end
  subgraph AWS["AWS account"]
    oidc["GitHub OIDC provider"]
    plan["terraform-plan<br/>read-only"]
    apply["terraform-apply<br/>baseline services only"]
    state["State bucket<br/>KMS, versioned"]
    trail["CloudTrail<br/>all regions"]
    logs["Trail bucket<br/>KMS, retained"]
    reads["Access-log bucket<br/>SSE-S3, retained"]
    gd["GuardDuty"]
    aa["Access Analyzer"]
    eb["EventBridge rule"]
    sns["security-alerts<br/>SNS, KMS"]
    acct["Account defaults<br/>S3, EBS, IMDSv2,<br/>snapshot / AMI sharing"]
  end
  people(["Security contact<br/>email"])
  rs -. requires .-> sec
  rs -. requires .-> tf
  tf -- "pull request" --> oidc --> plan
  tf -- "main, via environment" --> env --> oidc --> apply
  plan -. read .-> state
  apply -- "read / write" --> state
  apply --> trail & gd & aa & sns & acct
  trail --> logs
  logs -- "who read or wrote" --> reads
  gd -- "finding ≥ 7 or root use" --> eb --> sns --> people
```

| Root | Applied by | Resources |
|---|---|---|
| `infra/bootstrap` | An administrator, once and whenever the guardrails change | State bucket (adopted) and its KMS key, the GitHub OIDC provider, `terraform-plan` and `terraform-apply`, Dependabot alerts and security updates, the `main` ruleset, the `infrastructure` environment, the workflow's variables |
| `infra` | The `terraform` workflow, on `main` | CloudTrail and its bucket, the baseline KMS key, GuardDuty and its protection plans, Access Analyzer, the alert topic and routing, account-level defaults, the security contact, the budget |

The split is deliberate. Everything that **protects the workflow** (who it can assume, what it can touch, what a merge to `main` needs) is in `bootstrap`, which CI cannot apply. The workflow can only change what it was built to change.

## 3. Resource walkthrough

### 3.1 `infra/bootstrap`: the guardrails, applied by a person

**State** (`state.tf`). You create the bucket by hand ([§6.1](#61-state-bucket)), because Terraform needs it before it can run. An `import` block then adopts it, and from then on Terraform enforces:

- encryption with a dedicated KMS key, with yearly rotation;
- versioning, keeping 90 days of noncurrent versions and always the last 50;
- the public access block, and bucket-owner-enforced ownership (no ACLs);
- a policy that refuses anything but TLS;
- `prevent_destroy` on the bucket.

Locking uses S3 lock files (`use_lockfile`), so no DynamoDB table.

**Identities** (`main.tf`). One GitHub OIDC provider and two roles, both under the `/terraform/` path with one-hour sessions:

| Role | Trusted subject | Permissions |
|---|---|---|
| `terraform-plan` | `…:pull_request` of this repository | `ReadOnlyAccess`; on state, read objects and write `*.tflock` only |
| `terraform-apply` | `…:environment:infrastructure` of this repository | `ReadOnlyAccess`, state under `baseline/` only, and an inline policy limited to the baseline's services, mostly scoped to the baseline's resource names |

Subjects use GitHub's immutable format by default: `repo:OWNER@OWNER_ID/REPO@REPO_ID:…`. That format survives a rename and cannot be claimed by a repository recreated under the same name. Set `subject_format = "legacy"` for repositories created before 2026-07-15 that did not opt in.

The apply policy (`local.baseline_statements`) gives:

| Grant | Scope |
|---|---|
| `cloudtrail:*` | The trail's ARN |
| `s3:*` | The trail bucket and the access-log bucket only |
| S3 account public access block, EBS encryption by default, instance metadata defaults, snapshot and image public-access blocks | The account settings themselves |
| `kms:CreateKey`, `kms:TagResource` | `*`, because creating a key has no resource to scope to |
| `kms:*` | Keys (by ARN; see the state-key deny below) |
| `kms:CreateAlias`, `kms:UpdateAlias`, `kms:DeleteAlias` | `alias/security-baseline` |
| `guardduty:*` | All detectors |
| `access-analyzer:*` | `account-analyzer` |
| `events:*` | `guardduty-findings` |
| `sns:*` | `security-alerts` |
| `budgets:*` | `monthly-cost` |
| `account:PutAlternateContact`, `account:DeleteAlternateContact` | This account |
| `iam:CreateServiceLinkedRole` | Only for GuardDuty, its malware protection, and Access Analyzer |

Two denials matter more than the grants:

- **No IAM write except service-linked roles.** The apply role cannot create a user, a role or a policy, so a malicious change merged to `main` cannot mint itself a new identity. A test asserts this.
- **The state key is out of reach.** An explicit `Deny` with `NotAction` blocks everything on the state key except encrypt, decrypt, data-key generation and describe. The apply role can use that key, but cannot disable it, schedule its deletion or rewrite its policy, even though `kms:*` covers keys in general.

**GitHub** (`github.tf`). This file is the pipeline's "One-time setup", written as code:

| Resource | Setting |
|---|---|
| `github_repository_vulnerability_alerts` | Dependabot alerts on |
| `github_repository_dependabot_security_updates` | Security update pull requests on (applied after alerts) |
| `github_repository_ruleset.main` | On the default branch, **no bypass actors**: no deletion, no force-push, a pull request with `required_approvals` approvals (default 1), stale approvals dismissed, the last push approved by someone else, conversations resolved, and the checks `security-gate` and `terraform-ok` from GitHub Actions |
| `github_repository_environment.infrastructure` | Only `main` may deploy; administrators cannot bypass it; optional required reviewers, who cannot approve their own run |
| `github_actions_variable` | `AWS_REGION`, `AWS_ACCOUNT_ID`, `TF_STATE_BUCKET`, `TF_PLAN_ROLE_ARN` |
| `github_actions_environment_variable` | `TF_APPLY_ROLE_ARN`, in the environment only, so no other job sees it |

The role ARNs are identifiers, not secrets: without the OIDC trust they are useless. Holding them in variables keeps the workflow free of hard-coded account IDs.

### 3.2 `infra`: the baseline, applied by the pipeline

**Encryption** (`kms.tf`). One customer-managed key (`alias/security-baseline`), with yearly rotation, a 30-day deletion window and `prevent_destroy`. The key policy names who may use it:

- CloudTrail, only for this trail (`aws:SourceArn`) and this account's trail encryption context;
- EventBridge, only from this account, so it can publish into the encrypted topic.

**Audit trail** (`trail.tf`). One trail:

- multi-region, with global service events and log file validation (digest files, so tampering is detectable);
- management events read and write;
- encrypted with the baseline key.

The trail bucket has:

- public access blocked, ownership enforced and versioning;
- SSE-KMS with a Bucket Key, which cuts KMS requests and cost;
- a lifecycle that expires logs after `log_retention_days`. That defaults to 365 and validation refuses less;
- a policy that refuses non-TLS access and lets CloudTrail write only under `AWSLogs/<account>/`, only for this trail, only with `bucket-owner-full-control`;
- S3 server access logging, into the access-log bucket;
- `prevent_destroy`.

**Who read the audit log** (`access-logs.tf`). A change to the trail bucket is a management event, so the trail records it. Reading a log file is a data event, which this trail does not record (see §8). S3 server access logs fill that gap: every request to the trail bucket, reads included, with the identity that made it, lands in `s3-access-logs-<account>` under the prefix `cloudtrail-<account>/`, grouped by day. That bucket follows [AWS's rules for a destination](https://docs.aws.amazon.com/AmazonS3/latest/userguide/enable-server-access-logging.html):

- same account and region as the trail bucket;
- SSE-S3, because S3 cannot deliver logs into a bucket encrypted with SSE-KMS;
- no access logging of its own, or its logs would need another bucket;
- delivery granted by its bucket policy to `logging.s3.amazonaws.com`, only for the trail bucket (`aws:SourceArn`), only from this account (`aws:SourceAccount`), only under its prefix;
- ACLs disabled, public access blocked, versioning, a policy that refuses non-TLS access, logs kept for `log_retention_days`, and `prevent_destroy`.

**Detection** (`detection.tf`):

- **GuardDuty**, with findings published every 15 minutes. Every protection plan is explicit through `guardduty_features`, so none is on or off by accident:
  - on: S3 data events, EKS audit logs, EBS malware protection, RDS login events, Lambda network logs, AI Protection (Bedrock and SageMaker model invocations);
  - off: Runtime Monitoring, which needs an agent; turn it on when you run EKS, ECS or EC2 workloads;
  - off: AI Analyst, AI-written investigations of findings, a preview when this was written.

  AWS adds plans over time; a new one stays at its default until it is named here. The real run found two this way.
- **IAM Access Analyzer** of type `ACCOUNT`. It is free, and lists every resource shared outside the account: buckets, keys, roles, queues and so on.
- **Alerting.** An EventBridge rule sends a GuardDuty finding to the `security-alerts` topic (SNS, encrypted with the baseline key) when either:
  - its severity is at least `alert_severity`, which defaults to 7 (High);
  - its type starts with `Policy:IAMUser/RootCredentialUsage`, at any severity.

  The topic emails `alert_emails`. Its policy lets only that rule publish.

**Account defaults** (`main.tf`):

| Setting | Value | Why |
|---|---|---|
| S3 account public access block | All four on | No bucket in the account can become public, whatever its own settings say |
| EBS encryption by default | On | Every new volume and snapshot is encrypted |
| Instance metadata defaults | `http_tokens = required`, hop limit 2 | IMDSv2 for every new instance, the SSRF credential-theft path closed; 2 hops so containers still work |
| Snapshot block public access | `block-all-sharing` | EBS snapshots cannot be made public |
| Image block public access | `block-new-sharing` | AMIs cannot be made public |
| Alternate contact `SECURITY` | `security_contact` | AWS's security notices reach the right people |

**Spend** (`budget.tf`). A monthly cost budget of `monthly_budget_usd`. It emails the alert addresses when actual spend passes 80 % or forecast spend passes 100 %. An unexpected spike is often the first sign of a stolen credential (crypto-mining).

**Names contract.** The apply role's policy is written against fixed names (`account-trail`, `cloudtrail-<account>`, `s3-access-logs-<account>`, `alias/security-baseline`, `security-alerts`, `guardduty-findings`, `account-analyzer`, `monthly-cost`). Both roots declare the same map in `locals.tf`, and a test in each asserts it. A rename on one side alone fails the tests instead of failing the first apply with `AccessDenied`.

## 4. Security model

**What stops a bad change:**

1. A change to `infra/` reaches the account only through `main`.
2. `main` needs a reviewed pull request with `security-gate` and `terraform-ok` green. No bypass list, not even administrators.
3. The pull request's plan runs with a read-only role and shows exactly what will change. Fork pull requests are checked, but get no plan and no credentials.
4. The apply runs only in the `infrastructure` environment, from `main`. The role trusts that environment's subject and nothing else.
5. Even then, the apply role can touch only the baseline's services. It can create no identity, and cannot disable the key that protects the state.

**What is logged.** Every API call, in every region, goes to the trail, including the pipeline's own calls. Session names carry the run ID (`terraform-apply-<run_id>`), so each change traces back to a workflow run and its pull request.

**Residual risks, stated plainly:**

| Risk | Why it remains | Mitigation |
|---|---|---|
| A reviewed but malicious change weakens the baseline: it turns off GuardDuty, shortens retention (down to the 365-day floor) or deletes the alarm route | The apply role must be able to manage these services | Review; the plan in the pull request; the trail records it; `prevent_destroy` on the trail bucket and keys |
| The apply role holds `kms:*` on keys other than the state key | Key ARNs are random, so they cannot be pinned before creation | It cannot create principals to use them, and key deletion waits 30 days, in which the trail shows it |
| Bootstrap is applied from an administrator's machine | Something has to create the first trust | It is reviewed like code before apply; its state is versioned and encrypted |
| Regional services cover `region` only | GuardDuty, Access Analyzer and the EventBridge route are regional | The trail is multi-region; the next tier, or an SCP, restricts regions |
| Alerts go to email | No chat or paging integration at this size | Subscribe more endpoints to the `alerts_topic_arn` output |

## 5. Repository contract

| Path | Required | Purpose |
|---|---|---|
| `infra/` | Yes | The baseline root (this stack's `infra/`) |
| `infra/bootstrap/` | Yes | The guardrails root |
| `infra/terraform.tfvars` | Yes | Alert addresses, security contact, budget: settings, reviewed like code, no secrets |
| `.github/workflows/terraform.yml` | Yes | This stack's workflow |
| `.github/workflows/security.yml` | Yes | The [pipeline](../../../pipelines/devsecops/startup/README.md): the ruleset requires its `security-gate` check |

The pipeline's Trivy `iac` job also scans `infra/`. The two workflows check the same code from two angles: the pipeline's scan covers the whole repository; this workflow's `check` job adds fmt, validate, tests and TFLint.

## 6. One-time setup

### Values to replace

The values committed in this example are not yours. Each one ends with an `# EXAMPLE` comment. Replace the value, then delete the comment. Until every one is gone, the apply job stops at its first step, **No example values left**, before it asks for any credential, and prints the lines that remain.

| File | Values | Where to find yours |
|---|---|---|
| `infra/terraform.tfvars` | `alert_emails`; `security_contact` `email` and `phone`; `monthly_budget_usd` | §6.3: your security team's addresses and phone number, and the monthly spend that should raise an alert |
| `infra/bootstrap/terraform.tfvars` (copied from `infra/bootstrap/terraform.tfvars.example`, §6.2) | The bootstrap inputs | §6.2. An administrator applies bootstrap by hand, so the apply job's check does not cover this file: review it before `terraform apply`. |


Prerequisites: AWS administrator credentials for the account, GitHub administrator access to the repository, Terraform 1.17.

### 6.1 State bucket

```bash
aws s3api create-bucket --bucket "tfstate-111122223333" --region ca-central-1 --create-bucket-configuration LocationConstraint=ca-central-1
```

Use your own account ID and region. Leave the configuration empty: bootstrap adopts the bucket and applies every setting.

### 6.2 Bootstrap (an administrator)

```bash
cp infra/bootstrap/terraform.tfvars.example infra/bootstrap/terraform.tfvars
```

Fill in `account_id`, `region`, `state_bucket` and `repository`. The repository and owner IDs come from:

```bash
gh api repos/OWNER/REPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}'
```

Then apply with a token that can administer the repository:

```bash
cd infra/bootstrap
```

```bash
terraform init -backend-config="bucket=tfstate-111122223333" -backend-config="region=ca-central-1"
```

```bash
GITHUB_TOKEN="$(gh auth token)" terraform apply
```

`terraform.tfvars` in `bootstrap/` is ignored by git: it holds identifiers, but they are yours to share or not.

From now on, `main` requires both checks. Push the workflow files before (or in the same pull request as) the first change that needs them.

### 6.3 Baseline settings

Edit `infra/terraform.tfvars`: the `alert_emails`, the `security_contact` and `monthly_budget_usd`. The values committed here are `example.com` placeholders, each marked `# EXAMPLE` ("Values to replace", above).

### 6.4 First apply

1. Open a pull request with the settings. `terraform-ok` runs; the plan appears in the job summary.
2. Merge it. The `apply` job runs in the `infrastructure` environment, after any reviewers you configured approve it.
3. **Confirm the SNS subscriptions.** Each address in `alert_emails` receives an AWS confirmation email. Until it is confirmed, no alert reaches it.

## 7. Operating it

| Task | How |
|---|---|
| Change a setting | Pull request to `infra/`; read the plan; merge |
| Add an alert address | Add it to `alert_emails`; confirm the email |
| Send alerts to chat or paging | Subscribe an endpoint to the `alerts_topic_arn` output (AWS Chatbot, a Lambda, PagerDuty's SNS integration) |
| Alert on more findings | Lower `alert_severity` (4 includes Medium) |
| Run containers or EC2 | Set `RUNTIME_MONITORING = "ENABLED"` in `guardduty_features` |
| Change approvals, reviewers or the ruleset | Edit `bootstrap`, then re-apply it as an administrator |
| Triage a finding | GuardDuty console in `region`; the trail holds the API history (Athena or CloudTrail Lake when volume grows) |
| Review external access | Access Analyzer findings; archive the expected ones so new ones stand out |
| A plan fails with `AccessDenied` | The change uses a service or name outside the apply policy. Extend `local.baseline_statements` in bootstrap deliberately, and re-apply it |

## 8. Design decisions and trade-offs

| Decision | Alternative | Why |
|---|---|---|
| GitHub settings in bootstrap, applied by a person | A GitHub App token in CI | CI would hold a credential able to remove its own required checks. At this size, an administrator applying a reviewed change is simpler and safer |
| `github_repository` not managed | Adopting it | Adopting it would reset every setting it does not mention to the provider's defaults |
| An apply role limited to the baseline's services | `AdministratorAccess` | The usual shortcut; here a merge to `main` cannot grant itself more |
| One KMS key for the trail and the topic | Separate keys, or AWS-managed keys | EventBridge cannot publish to a topic encrypted with the AWS-managed SNS key; one key keeps the policy readable |
| Root use alerted at any severity | Severity only | Root use is rare and always worth a look; GuardDuty rates it Low |
| Management events only in the trail | S3 and Lambda data events | Data events are billed per event; GuardDuty's S3 protection already analyses them for threats |
| No CloudWatch Logs copy of the trail (AWS-0162, accepted) | Stream the trail to a log group | Costs per GB ingested; GuardDuty and Access Analyzer do the detection a metric filter would |
| Reads of the audit log recorded by S3 server access logs | CloudTrail S3 data events on the trail bucket | Access logs are free apart from storage; data events are billed per event. Both record who read a log file; without either, nobody could tell |
| No access logging of the access-log bucket itself (AWS-0089, accepted) | A third bucket | AWS says a destination bucket should not log itself; each level would need one more |
| SSE-S3 on the access-log bucket (AWS-0132, accepted) | The baseline KMS key | S3 cannot deliver access logs into an SSE-KMS bucket |
| No cross-region replication of logs | Replication | One account, one region of operations; the archive with Object Lock comes at the next tier |
| One approval by default | Zero | Two people see each change; set `required_approvals = 0` for a team of one, knowingly |
| Secret scanning not configured | GitHub secret scanning | Paid for private repositories; the pipeline's Gitleaks job covers it |

## 9. When to move to the next tier

- You need **compliance evidence** (SOC 2, ISO 27001): Security Hub with standards, AWS Config.
- You ship **container images or EC2**: Inspector, and GuardDuty Runtime Monitoring.
- Audit logs must be **tamper-proof**: a separate archive with S3 Object Lock.
- You have **GitHub Code Security**: require code-scanning results on `main`.
- You have a **second account**, or need **guardrails nobody in the account can lift**: AWS Organizations and SCPs, which is the Enterprise tier.

The first four are in [Scale-up](../scaleup/README.md).

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (both roots, aws 6.75.0, github 6.13.0, Terraform 1.17.3) | Valid |
| TFLint 0.66 (`terraform` preset `all`, AWS ruleset 0.50) | No issues |
| Trivy 0.77 `config`, with the workflow's `TF_VAR_*` (`scripts/lint-iac-vars/`) | No findings. Three accepted and justified inline: AWS-0162 (trail to CloudWatch Logs), and on the access-log bucket AWS-0089 (its own access logging) and AWS-0132 (SSE-S3) |
| Checkov 3.4.15 | 75 passed, 0 failed, 12 skipped, each skip justified inline |
| `terraform test` | bootstrap 12/12, baseline 10/10 |
| actionlint, shellcheck, zizmor | Clean |

**What the tests check:**

- Bootstrap:
  - each role's exact trust, and legacy subjects;
  - that the apply role's only IAM action is `CreateServiceLinkedRole`, and the state-key deny;
  - that the plan role writes lock files only;
  - the ruleset's checks and empty bypass list, and a team of one;
  - the environment and its reviewers, the names contract, and input validation.
- Baseline: a multi-region, validated trail; that only this trail writes logs; that reads of the trail bucket are logged, and only S3's log delivery for this account's trail bucket may write the access logs; key use limited to named services; that findings and root use reach the topic; that every GuardDuty plan is explicit; the account defaults; the names contract; input validation.

**The tests were checked against regressions.** Each of these was introduced deliberately, made a test fail, then was reverted:

1. The apply role granted `iam:PutRolePolicy`.
2. The apply role trusting `ref:refs/heads/main` instead of the environment.
3. `terraform-ok` removed from the ruleset.
4. The root-use alert removed.
5. A single-region trail.
6. CloudTrail allowed to write anywhere in its bucket.
7. A renamed alert topic, breaking the names contract.
8. The access-log delivery without its `aws:SourceAccount` condition.
9. The access-log bucket encrypted with SSE-KMS.

**Run for real** (2026-12-21, [cyberpunk042/devsecops-startup-demo](https://github.com/cyberpunk042/devsecops-startup-demo)), in a new standalone account in `ca-central-1`:

- **Bootstrap**, applied by hand: the state bucket imported, 25 resources created, 1 changed.
- **First `terraform` run**: Trivy stopped it with AWS-0163, no access logging on the trail bucket. The old exception said that reads were in the trail, which was wrong: reading a log file is a data event, and the trail does not record those. The fix is the access-log bucket in [`access-logs.tf`](./infra/access-logs.tf).
- **First apply from `main`**: it created 37 of 38 resources, then GuardDuty refused every call, because the account was on AWS's free plan. After the upgrade to the paid plan, the same job applied the last 7. §1 of the tutorial now requires the paid plan.
- **Afterwards**:
  - The trail was logging, and GuardDuty published every 15 minutes.
  - A sample finding of severity 8.0 reached the inbox, through one EventBridge invocation and one SNS delivery, with no failures.
  - A pull request naming the two GuardDuty plans this stack had not listed (AI Protection, AI Analyst) planned 2 to add and applied them.
  - A deliberate read of one trail file appeared in the access logs about 73 minutes later, with the reader, the key and the size.
- **The scoped apply policy was enough**: no `AccessDenied` on any apply. The items below still apply to other accounts.
- **Teardown**, the same day, by the tutorial's §11: the plan was destroy-only, and afterwards no stack resource remained except the two keys waiting out their deletion period. §11 used to say the key's alias remains; the destroy removes it, and §11 now says so.

**Not validated, and what to watch for on a first apply:**

- **IAM evaluation is not tested.** Mock providers check the policy documents, not what AWS allows. A missing action in the apply policy shows up as `AccessDenied` on the first apply ([§7](#7-operating-it)).
- **GuardDuty may already exist.** A detector created earlier, in the console or by another tool, makes the apply fail. Import it with an `import` block.
- **Access Analyzer quotas and account-level settings** are applied once per region. A second stack managing them in the same account would fight this one.
- **SNS email subscriptions** stay pending until confirmed, and Terraform cannot confirm them.
- **The first bootstrap apply writes its state before the bucket's KMS encryption exists.** That object is encrypted with S3-managed keys until the next write.

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check, plan on pull requests, apply on `main` through the `infrastructure` environment |
| [`infra/bootstrap/state.tf`](./infra/bootstrap/state.tf) | State bucket (adopted) and its KMS key |
| [`infra/bootstrap/main.tf`](./infra/bootstrap/main.tf) | GitHub OIDC provider, `terraform-plan`, `terraform-apply` and their policies |
| [`infra/bootstrap/github.tf`](./infra/bootstrap/github.tf) | Dependabot, the `main` ruleset, the `infrastructure` environment, workflow variables |
| [`infra/bootstrap/locals.tf`](./infra/bootstrap/locals.tf) | Subjects and the baseline names contract |
| [`infra/bootstrap/tests/bootstrap.tftest.hcl`](./infra/bootstrap/tests/bootstrap.tftest.hcl) | Bootstrap unit tests |
| [`infra/bootstrap/terraform.tfvars.example`](./infra/bootstrap/terraform.tfvars.example) | Bootstrap inputs |
| [`infra/kms.tf`](./infra/kms.tf) | Baseline key and its policy |
| [`infra/trail.tf`](./infra/trail.tf) | CloudTrail and its bucket |
| [`infra/access-logs.tf`](./infra/access-logs.tf) | The access-log bucket, which records reads of the trail bucket |
| [`infra/detection.tf`](./infra/detection.tf) | GuardDuty, Access Analyzer, alert routing |
| [`infra/main.tf`](./infra/main.tf) | Account-level defaults and the security contact |
| [`infra/budget.tf`](./infra/budget.tf) | Monthly budget |
| [`infra/locals.tf`](./infra/locals.tf) | The names contract |
| [`infra/terraform.tfvars`](./infra/terraform.tfvars) | Baseline settings |
| [`infra/tests/baseline.tftest.hcl`](./infra/tests/baseline.tftest.hcl) | Baseline unit tests |
| [`infra/.tflint.hcl`](./infra/.tflint.hcl) | TFLint configuration |
