# DevSecOps · Scale-up — an audited, continuously checked AWS account and a code-scanning gate, as code

**What this is.** The Terraform code, kept in a repository owned by the security team, that makes one AWS account auditable and continuously checked, and that makes the [DevSecOps · Scale-up pipeline](../../../pipelines/devsecops/scaleup/README.md)'s results block merges in the application repository. It builds on [DevSecOps · Startup](../startup/README.md) and keeps everything that stack does.

**The problem it solves.** With several teams and the first audits (SOC 2, ISO 27001), "we have logs" is no longer enough. Auditors ask for logs nobody can delete, a history of how every resource was configured, a score against a published security standard, and proof that the security settings can only be changed after review. The pipeline's code-scanning results also need to actually block merges, and that rule must not be something an application team can switch off.

**How it works**, in four steps:

1. **A separate repository, a security reviewer.** Changes are pull requests in the security repository. Each shows a read-only plan. After merge, each part is planned again, and that saved plan is applied only once a security reviewer who did not start the run approves it.
2. **Logs that cannot be deleted.** Every API call in every region is archived in a bucket with Object Lock, which refuses deletion for a year. In the default mode no Terraform role can lift it but an account administrator still can; the stricter mode and why it is not the default are in §8. AWS Config records the configuration history of every resource.
3. **Continuous checks and one alert route.** Security Hub scores the account against two published standards. GuardDuty watches for threats, now also inside running containers and machines; Inspector rescans deployed images and machines as new vulnerabilities are published; Access Analyzer reports what is shared outside the account and access nobody has used for 90 days. High and critical findings from all of them, and any use of the root login, are emailed to the security team.
4. **The gate in the application repository.** A ruleset named `security`, with no exceptions, requires `security-gate` and blocks merges on high CodeQL alerts. It sits alongside the DevOps team's own `main` rules without replacing them.

**What you need:** one AWS account, GitHub Code Security on the application repository, a security repository with a security reviewer, two GitHub Apps (§6.2), and an administrator for the bootstrap. **What you get:** audit evidence without buying a SIEM, every serious finding in one place and one inbox, and security settings that only the security team can change, after review.

The infrastructure behind the [DevSecOps · Scale-up pipeline](../../../pipelines/devsecops/scaleup/README.md). The pipeline scans code, dependencies, workflows and images on every change. This stack does three things:

- It makes the AWS account **auditable and continuously checked**:
  - every API call archived where nobody can delete it;
  - every resource's configuration history;
  - checks against published standards;
  - vulnerability scanning of what is deployed, not only what was built;
  - unused access reported.
- It turns the pipeline's "One-time setup" into code: `security-gate` and **CodeQL results** required on `main`, with high alerts blocking the merge.
- It runs from a **dedicated security repository**: every change is the plan that was reviewed, applied after a security reviewer approves it.

It grows out of [DevSecOps · Startup](../startup/README.md). Everything that stack does is here too, and §3 marks what is new.

> **Status: statically validated.** Checks run:
> - formatted, and validated against the real `hashicorp/aws` 6.75 and `integrations/github` 6.13 schemas;
> - linted with TFLint;
> - scanned with Trivy and Checkov;
> - unit-tested with `terraform test` against mock providers, and the tests were themselves checked against fourteen deliberate regressions ([§10](#10-validation-and-known-limitations)).
>
> It has not been applied to a real account from this repository.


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
| SOC 2 (System and Organization Controls 2), ISO (International Organization for Standardization) 27001 | Two common security audits and certifications. |
| SIEM (security information and event management) | A paid tool that collects and correlates security logs; this stack gives audit evidence without one. |
| AWS (Amazon Web Services), root user | Amazon's cloud, and the account's master login, which should almost never be used. |
| IAM (Identity and Access Management) role, ARN (Amazon Resource Name) | A role is an identity with fixed permissions that a trusted party assumes for a short time. An ARN is the unique name of an AWS resource. |
| CloudTrail, S3 (Simple Storage Service) Object Lock | CloudTrail records every API call. Object Lock makes S3 refuse to delete or overwrite the logs until a date: in GOVERNANCE (governance) mode an account administrator can still lift it, in COMPLIANCE (compliance) mode nobody can. |
| AWS Config | A service that records every change to every resource's configuration. |
| Security Hub CSPM (cloud security posture management) | AWS's service that scores the account against standards and gathers the findings of the other services. |
| FSBP (AWS Foundational Security Best Practices), CIS (Center for Internet Security) benchmark | The two standards Security Hub checks the account against here: AWS's own, and CIS AWS Foundations v3.0.0. |
| GuardDuty, Runtime Monitoring | AWS's threat detection; Runtime Monitoring adds an agent that watches inside running containers and machines. |
| AI (artificial intelligence) Protection, AI Analyst | Two GuardDuty plans: one watches calls to Amazon Bedrock and SageMaker models, the other writes investigations of findings (a preview). |
| Amazon Inspector, CVEs (Common Vulnerabilities and Exposures) | Inspector rescans deployed images, machines and functions whenever a new vulnerability (CVE) is published. |
| IAM Access Analyzer | Reports resources shared outside the account and, as a paid option, permissions unused for 90 days. |
| EventBridge, SNS (Simple Notification Service) | EventBridge routes findings by rules; SNS emails them. |
| Amazon ECR (Elastic Container Registry), EC2 (Elastic Compute Cloud), AMI (Amazon Machine Image), ECS (Elastic Container Service), EBS (Elastic Block Store), Lambda | AWS's image registry, virtual machines and their images, container service, disks, and functions: the things Inspector and GuardDuty watch. |
| KMS (Key Management Service), SSE (server-side encryption), TLS (Transport Layer Security) | KMS holds the encryption keys; SSE-KMS encrypts stored data with one of them, SSE-S3 with a key S3 manages. TLS encrypts connections, and the buckets refuse anything without it. |
| ACLs (access control lists) | An older per-object S3 permission system, disabled by bucket-owner-enforced ownership. |
| IMDSv2 (Instance Metadata Service version 2) | The safer way for a virtual machine to read its own credentials, required by default. |
| Ruleset, CodeQL, code scanning | A ruleset is a set of GitHub rules on a branch. CodeQL is GitHub's code scanner; code scanning results can be required to merge. |
| GitHub environment | `infra-account` and `infra-github`: the gates an apply must pass, with a security reviewer. |
| GitHub App | An app installed on chosen repositories with chosen permissions; one reads GitHub settings for plans, one changes them for applies. |
| ADRs (architecture decision records) | Short documents recording a design decision and its reason; one place to note why a control was disabled. |
| SARIF (Static Analysis Results Interchange Format) | The file format scanners use to send findings to GitHub code scanning; Checkov's results go there. |

## 1. Who this is for

| Aspect | Detail |
|---|---|
| Team | 15–100 engineers, several teams, one or two people who own security |
| Cloud | One AWS account for the product, staging and production side by side (as in [DevOps · Scale-up](../../devops/scaleup/README.md)) |
| Repositories | The application (pipeline `devsecops.yml`), and this one, owned by the security team |
| GitHub | GitHub Code Security on the application repository (paid for private repositories), so CodeQL results can gate merges |
| Wants | Evidence for an audit (SOC 2, ISO 27001) without a SIEM: a log nobody can tamper with, a configuration history, a posture score against a standard. Security settings that only the security team can change, and only after review |
| Does not need yet | Several AWS accounts, guardrails nobody in the account can lift (SCPs), findings across an organisation. These arrive at Enterprise |

## 2. Infrastructure at a glance

```mermaid
flowchart LR
  subgraph Sec["Security repository"]
    tf["terraform.yml<br/>plan → review → apply"]
    envs["infra-account · infra-github<br/>security reviewer"]
  end
  subgraph App["Application repository"]
    gate["security-gate · CodeQL"]
    rs["Ruleset security<br/>no bypass"]
  end
  subgraph AWS["AWS account"]
    roles["terraform-plan<br/>terraform-apply-account<br/>terraform-apply-github"]
    trail["CloudTrail<br/>all regions"]
    archive["Audit archive<br/>Object Lock"]
    reads["Access-log bucket<br/>SSE-S3"]
    cfg["AWS Config"] --> hist["Config history"]
    sh["Security Hub CSPM<br/>FSBP · CIS 3.0"]
    gd["GuardDuty<br/>+ Runtime Monitoring"]
    insp["Inspector<br/>ECR · EC2 · Lambda"]
    aa["Access Analyzer<br/>external · unused"]
    eb["EventBridge"] --> sns["security-alerts"]
  end
  people(["Security team"])
  tf --> envs --> roles
  roles -- account --> trail & cfg & sh & gd & insp & aa
  roles -. "App token" .-> rs
  rs -. requires .-> gate
  trail --> archive
  archive & hist -- "who read or wrote" --> reads
  cfg --> sh
  gd & insp & aa --> sh
  sh -- "HIGH · CRITICAL" --> eb
  gd -- "root use" --> eb
  sns --> people
```

| Root | Applied by | Resources |
|---|---|---|
| `bootstrap` | An administrator, once and whenever an identity or a gate changes | State bucket (adopted) and its KMS key; the GitHub OIDC provider; `terraform-plan`, `terraform-apply-account`, `terraform-apply-github`; this repository's environments, variables, ruleset and Dependabot alerts |
| `account` | `terraform.yml`, environment `infra-account` | Baseline key, CloudTrail and its Object Lock archive, AWS Config and its history bucket, Security Hub and its standards, GuardDuty and its plans, Inspector, both Access Analyzers, alert routing, account defaults, security contact, budget |
| `github` | `terraform.yml`, environment `infra-github` | Dependabot alerts and security updates of the application repository, and its `security` ruleset |

## 3. Resource walkthrough

### 3.1 `bootstrap`: identities and gates, applied by a person

**State** (`state.tf`). As in Startup: an adopted bucket with a dedicated KMS key, versioning, TLS only, `prevent_destroy`. **New:** one state prefix per scope (`account/`, `github/`). The bucket policy denies each apply role every other prefix. That deny is needed, not decorative: `ReadOnlyAccess` can read every object.

**Identities** (`main.tf`). All under `/terraform/`, one-hour sessions, exact subjects of the security repository only. The application repository cannot assume any of them, and a test asserts it.

| Role | Trusted subject | Permissions |
|---|---|---|
| `terraform-plan` | `…:pull_request`, `…:ref:refs/heads/main` | `ReadOnlyAccess`; read every state; write `*.tflock` only |
| `terraform-apply-account` | `…:environment:infra-account` | `ReadOnlyAccess`; its state; the account baseline's services, scoped to its names where AWS allows |
| `terraform-apply-github` | `…:environment:infra-github` | Its state, and nothing else in AWS. Its other provider is GitHub, through an App token |

`terraform-apply-account`'s policy (`local.account_statements`):

| Grant | Scope |
|---|---|
| `cloudtrail:*` | `account-trail` |
| `s3:*` | The two log buckets |
| `guardduty:*`, `securityhub:*`, `inspector2:*`, `config:*` | `*`: these services have no resource-level permissions for most of their configuration actions |
| `access-analyzer:*` | The two analyzers |
| `events:*` | The two alert rules |
| `sns:*` | `security-alerts` |
| `kms:*` | Keys by ARN, and the `alias/security-baseline` alias |
| `budgets:*` | `monthly-cost` |
| S3 account public access block, EC2 account defaults, `account:*AlternateContact` | The account's own settings |
| `iam:CreateServiceLinkedRole` | Seven named AWS services only |
| `iam:TagRole`, `iam:UntagRole`, `iam:PassRole` (to `config.amazonaws.com`) | AWS Config's service-linked role only |

Three denials:

- **`ProtectAuditLogs`**: no `s3:BypassGovernanceRetention`, `DeleteObject`, `DeleteObjectVersion` or `DeleteBucket` on the three log buckets (archive, Config history, access logs). An explicit deny also beats anything a bucket policy could grant, so a merged change cannot rewrite the policy to give itself the bypass.
- **`NotTheStateKey`**: everything but use of the state key.
- **The state bucket policy**: other scopes' prefixes.

**Gates** (`github.tf`), on this repository:

| Resource | Setting |
|---|---|
| `github_repository_environment.infra` | `infra-account` and `infra-github`: only `main`, **a security reviewer on every apply**, who cannot approve their own run; no administrator bypass |
| `github_repository_ruleset.security_main` | A reviewed pull request (stale approvals dismissed, last push approved by someone else, threads resolved) and `terraform-ok` from GitHub Actions |
| `github_actions_variable` | `AWS_REGION`, `AWS_ACCOUNT_ID`, `TF_STATE_BUCKET`, `TF_PLAN_ROLE_ARN`, `APP_REPOSITORY`, and the two Apps' **client IDs** |
| `github_actions_environment_variable` | `TF_APPLY_ROLE_ARN`, per environment |
| `github_repository_vulnerability_alerts` | Dependabot alerts for this repository too |

The App **private keys** are Actions secrets you set by hand ([§6.2](#62-two-github-apps-and-the-organisations-security-configuration)). No secret passes through Terraform, its plans or its state.

### 3.2 `account`: the AWS security baseline

Carried over from Startup unchanged:

- the baseline KMS key;
- account defaults: S3 Block Public Access, EBS encryption and IMDSv2 by default, snapshot and AMI public-sharing blocks;
- the security contact;
- the budget.

**New or changed:**

**Audit archive** (`trail.tf`). The multi-region trail, with log file validation, now writes to `audit-archive-<account>`:

- **S3 Object Lock**, enabled at creation, as it can only be. Every log version is locked for `log_lock.days` (365) in `log_lock.mode`:
  - `GOVERNANCE` (default): no Terraform role can bypass it, but an account administrator still can.
  - `COMPLIANCE`: nobody can, not even root, until each lock expires.

  [§8](#8-design-decisions-and-trade-offs) explains why the default is the weaker mode.
- Expiry after `log_retention_days` (400 by default). Validation refuses a lock longer than the retention.
- KMS with a Bucket Key; a policy that lets only this trail write, only under this account's prefix.
- S3 server access logging, into the access-log bucket (below).

**Configuration history** (`config.tf`). One AWS Config recorder:

- every supported resource type, including global ones (IAM) and types AWS adds later;
- continuous recording;
- a daily snapshot, delivered to `config-history-<account>`, encrypted with the baseline key.

That bucket is separate because **AWS Config cannot deliver to a bucket whose Object Lock has a default retention**. It is versioned, logs its requests to the access-log bucket, and is protected from Terraform deletes by `ProtectAuditLogs` instead. Config's service-linked role is a Terraform resource: Config does not create it when called through the API.

**Who read the audit logs** (`access-logs.tf`). A change to the archive or the Config history is a management event, so the trail records it. Reading a file is a data event, which this trail does not record, and both buckets use a Bucket Key, so a read does not even leave a `kms:Decrypt` per object. S3 server access logs fill that gap: every request to either bucket, reads included, with the identity that made it, lands in `s3-access-logs-<account>`, under `audit-archive-<account>/` and `config-history-<account>/`, grouped by day. A third bucket, because AWS says a log destination "must not have a default retention period" for Object Lock. It follows [AWS's rules for a destination](https://docs.aws.amazon.com/AmazonS3/latest/userguide/enable-server-access-logging.html):

- same account and region as the buckets it logs;
- SSE-S3, because S3 cannot deliver logs into a bucket encrypted with SSE-KMS;
- no access logging of its own, or its logs would need another bucket;
- delivery granted by its bucket policy to `logging.s3.amazonaws.com`, only for the two audit buckets (`aws:SourceArn`), only from this account (`aws:SourceAccount`), each under its own prefix;
- ACLs disabled, public access blocked, versioning, a policy that refuses non-TLS access, logs kept for `log_retention_days`, `prevent_destroy`, and `ProtectAuditLogs`.

The state bucket needs none of this: it has no Bucket Key on purpose, so every state read is its own `kms:Decrypt`, which the trail keeps.

**Posture** (`securityhub.tf`). Security Hub CSPM:

- Default standards off, because they include the superseded CIS 1.2.0. Instead it subscribes to **AWS Foundational Security Best Practices v1.0.0** and **CIS AWS Foundations Benchmark v3.0.0**.
- Consolidated control findings (one finding per control).
- New controls enabled automatically.

Its controls are evaluated on Config's records. GuardDuty, Inspector and Access Analyzer send their findings here by themselves.

**Detection and scanning** (`detection.tf`):

| Service | Setting |
|---|---|
| GuardDuty | As in Startup (AI Protection on, AI Analyst off), plus **Runtime Monitoring**, with GuardDuty managing its own agents on EKS (add-on), ECS Fargate and EC2. DevOps · Scale-up runs EKS |
| Inspector | Continuous scanning of **ECR images**, **EC2 instances** and **Lambda** functions. The pipeline scans an image when it is built; Inspector rescans it while it runs, as new CVEs are published |
| Access Analyzer, external | Free: anything shared outside the account |
| Access Analyzer, unused access | Roles, users, keys and permissions unused for 90 days; paid per role and user, `unused_access_days = null` turns it off |

**Alerting** (`alerting.tf`). Two EventBridge rules into the encrypted `security-alerts` topic, e-mailed:

| Rule | Pattern |
|---|---|
| `securityhub-findings` | `Security Hub Findings - Imported`, severity `HIGH` or `CRITICAL`, workflow `NEW`, record `ACTIVE`: every source, one route |
| `root-credential-use` | GuardDuty `Policy:IAMUser/RootCredentialUsage*`, any severity (GuardDuty rates it Low) |

The topic policy lets only those two rules publish.

**Names contract.** `bootstrap/locals.tf` and `account/locals.tf` declare the same eleven names, and a test in each asserts them.

### 3.3 `github`: the application repository's gate

| Resource | Setting |
|---|---|
| `github_repository_vulnerability_alerts` | Dependabot alerts |
| `github_repository_dependabot_security_updates` | Security update pull requests |
| `github_repository_ruleset.security` | On the default branch, **no bypass actors**: `security-gate` required from GitHub Actions (integration 15368); **code scanning results required**: CodeQL, merge blocked by security alerts `high_or_higher` and by error-level alerts |

It is named `security`, not `main`, on purpose. [DevOps · Scale-up](../../devops/scaleup/README.md) owns the application's `main` ruleset (pull requests, approvals, `ci`). GitHub enforces every active ruleset together, so this one adds the security requirements without taking over the rest, and each team changes only its own.

Validation refuses dropping `security-gate` from `required_checks`, or a security threshold of `none`.

## 4. Security model

**What stops a bad change:**

1. Infrastructure changes live in the security repository. The application's contributors cannot merge there.
2. `main` there needs a reviewed pull request with `terraform-ok` green. No bypass list.
3. The pull request shows both plans, made with the read-only role and the read-only App.
4. On `main`, each root is planned again, read-only. The apply job applies **that saved plan file**, and only after a security reviewer, who did not start the run, approves the `infra-<scope>` environment. Terraform refuses the plan if the state changed in between.
5. Even then:
   - the account role can touch only the baseline's services, and create no principal;
   - it cannot shorten a lock, delete a log or a log bucket, or administer the state key;
   - the GitHub role has no AWS access beyond its state, and its App is installed on the application repository only.

**What is recorded:**

- every API call, in an archive locked for a year;
- every configuration change, in Config;
- every apply, as a workflow run with an environment approval;
- every apply's CloudTrail session name, `tf-apply-<scope>-<run_id>`.

**Residual risks, stated plainly:**

| Risk | Why it remains | Mitigation |
|---|---|---|
| A reviewed, approved change weakens detection: it disables a GuardDuty plan, unsubscribes a standard, mutes a rule | The account role must manage these services | Two reviews; the plan shows it; the trail records it in a locked archive. SCPs that forbid disabling these services are the Enterprise answer |
| `guardduty:*`, `securityhub:*`, `inspector2:*`, `config:*` on `*` | No resource-level permissions for their configuration actions | They are confined to security services. Security Hub's own controls flag disabled detectors |
| `GOVERNANCE` lock can be bypassed by an account administrator | Chosen so a mistaken first setup can be undone ([§8](#8-design-decisions-and-trade-offs)) | Switch to `COMPLIANCE`; the bypass is a logged API call |
| Lowering `log_lock.days` affects new logs | S3 keeps existing versions under their original lock | Reviewed like any change; validation keeps it ≥ 365 |
| Regional services cover `region` only | Security Hub, Config, GuardDuty and Inspector are regional | The trail is multi-region; Security Hub's cross-region aggregation and organisation-wide enablement are Enterprise |
| An App private key leaks | Keys are long-lived | The read-only App cannot write. The writing App's key is an environment secret behind a reviewer. Rotate both yearly |

## 5. Repository contract

**This repository:**

| Path | Purpose |
|---|---|
| `bootstrap/`, `account/`, `github/` | The three roots |
| `account/terraform.tfvars` | Alert addresses, security contact, budget, optional overrides: reviewed like code, no secrets |
| `.github/workflows/terraform.yml`, `_root.yml` | The workflow |
| Secrets `GH_PLAN_APP_KEY` (repository), `GH_APPLY_APP_KEY` (environment `infra-github`) | The two Apps' private keys |

**The application repository** must run the [DevSecOps · Scale-up pipeline](../../../pipelines/devsecops/scaleup/README.md):

- its `security-gate` job;
- CodeQL uploading results for the pull request.

Without them, the `security` ruleset blocks every merge, by design.

## 6. One-time setup

### Values to replace

The values committed in this example are not yours. Each one ends with an `# EXAMPLE` comment. Replace the value, then delete the comment. Until every one is gone, the apply job stops at its first step, **No example values left**, before it asks for any credential, and prints the lines that remain.

| File | Values | Where to find yours |
|---|---|---|
| `account/terraform.tfvars` | `alert_emails`; `security_contact` `email` and `phone`; `monthly_budget_usd` | §6.4: your security team's addresses and phone number, and the monthly spend that should raise an alert |
| `bootstrap/terraform.tfvars` (copied from `bootstrap/terraform.tfvars.example`, §6.3) | The bootstrap inputs | §6.3. An administrator applies bootstrap by hand, so the apply job's check does not cover this file: review it before `terraform apply`. |


Prerequisites: AWS administrator credentials for the account; administrator access to both repositories; an organisation owner for §6.2; Terraform 1.17.

### 6.1 State bucket

```bash
aws s3api create-bucket --bucket "tfstate-security-111122223333" --region ca-central-1 --create-bucket-configuration LocationConstraint=ca-central-1
```

### 6.2 Two GitHub Apps, and the organisation's security configuration

There are two Apps because a pull request can edit the workflow. Any key a pull-request job can reach must therefore be unable to write.

| App | Repository permissions | Installed on | Credentials |
|---|---|---|---|
| `security-reader` | Administration: **read**; Metadata: read | The application repository only | Client ID → `github_apps.plan_client_id`; private key → **repository** secret `GH_PLAN_APP_KEY` |
| `security-writer` | Administration: **read and write**; Metadata: read | The application repository only | Client ID → `github_apps.apply_client_id`; private key → secret `GH_APPLY_APP_KEY` of the **`infra-github` environment**, once bootstrap has created it |

Then, as an organisation owner:

1. Open *Settings → Advanced Security → Configurations*.
2. Apply a configuration that enables **GitHub Code Security** and **Secret Protection** (secret scanning with push protection) to the application repository.

Terraform leaves this to the organisation's configuration ([§8](#8-design-decisions-and-trade-offs)).

### 6.3 Bootstrap (an administrator)

```bash
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars
```

Fill in the account, the bucket, both repositories, the security reviewers' team ID and the Apps' client IDs. Then:

```bash
cd bootstrap
```

```bash
terraform init -backend-config="bucket=tfstate-security-111122223333" -backend-config="region=ca-central-1"
```

```bash
GITHUB_TOKEN="$(gh auth token)" terraform apply
```

Add `GH_APPLY_APP_KEY` to the `infra-github` environment now that it exists.

### 6.4 Baseline settings

Edit `account/terraform.tfvars`: the `alert_emails`, the `security_contact` and `monthly_budget_usd`. The committed values are `example.com` placeholders, each marked `# EXAMPLE` ("Values to replace", above).

### 6.5 First apply

1. Open a pull request with the settings. Both plans appear in the job summaries.
2. Merge it. The `account` and `github` jobs plan again, then wait for a security reviewer on `infra-account` and `infra-github`.
3. **Confirm the SNS subscriptions**: each address receives an AWS confirmation email.
4. Expect Security Hub's first score after Config's first recording, within a day. Read it before deciding which controls to disable.

## 7. Operating it

| Task | How |
|---|---|
| Change a setting | Pull request → read both plans → merge → approve each `infra-*` environment after reading its plan again |
| Triage an alert | Security Hub console in `region`. Set the finding's workflow status (`NOTIFIED`, `SUPPRESSED`, `RESOLVED`): it stops being re-sent |
| Disable a control that does not apply | Security Hub *Controls* page, with a reason; record it in this repository's README or ADRs |
| Add a standard | Add it to `securityhub_standards` (`<name>/v/<version>`, e.g. `nist-800-53/v/5.0.0`) |
| Alert on Medium findings | Add `MEDIUM` to `alert_severities`; expect many more emails |
| Send alerts to chat or paging | Subscribe an endpoint to the `alerts_topic_arn` output |
| Read old logs | `audit-archive-<account>/AWSLogs/<account>/CloudTrail/…`; validate with `aws cloudtrail validate-logs` |
| Move to `COMPLIANCE` | Set `log_lock = { mode = "COMPLIANCE", days = 365 }`. New logs only; it cannot be undone for them |
| An approval timed out | The saved plan expires with the run; re-run the workflow on `main` |
| A plan fails with `AccessDenied` | The change uses a service or name outside `local.account_statements`. Extend it in bootstrap deliberately, then re-apply bootstrap |

## 8. Design decisions and trade-offs

| Decision | Alternative | Why |
|---|---|---|
| A dedicated security repository | `infra/` in the application repository, as in Startup | Different owners and reviewers. Security settings change only through the security team. Its history is the audit record of the controls |
| Two separate log buckets | One Object Lock bucket for everything | AWS Config cannot deliver to a bucket whose Object Lock has a default retention |
| Reads of the archive and the Config history recorded by S3 server access logs, in a third bucket | CloudTrail S3 data events on both buckets | Access logs are free apart from storage; data events are billed per event. A destination cannot have Object Lock retention, nor SSE-KMS (AWS-0132, accepted), nor usefully log itself (AWS-0089, accepted) |
| `GOVERNANCE` by default | `COMPLIANCE` | A wrong `COMPLIANCE` setup cannot be undone for a year, not even by AWS support. Terraform roles are denied the bypass either way; switch once the retention is settled |
| Security Hub's default standards off | Accept them | They include CIS v1.2.0; v3.0.0 replaces it. Two versions of one benchmark double the findings |
| One route for findings, from Security Hub | One rule per service | Severity is normalised there; workflow status lets a triaged finding stop being re-sent |
| Code Security enabled by the organisation's configuration, not Terraform | `github_repository.security_and_analysis` | That resource would adopt and reset every other repository setting. The organisation's configuration is GitHub's way to apply it at scale. The ruleset fails closed if results are missing |
| A `security` ruleset beside `main` | Edit DevOps' `main` ruleset | Rulesets layer; each team owns its own and cannot remove the other's requirements |
| Service-scoped apply policy | `PowerUserAccess` plus a boundary (DevOps · Scale-up) | The baseline touches few services; a precise policy is affordable, and the security stack should not hold the broadest role in the account |
| Two Apps, tokens not narrowed in the workflow | One App, or narrowed tokens | The App's installation permissions are the single place they are defined (recorded inline for zizmor) |
| Runtime Monitoring on by default | Off, as in Startup | Scale-up runs containers (DevOps · Scale-up's EKS). It is billed per vCPU monitored |

## 9. When to move to the next tier

- More than one AWS account, or an incident in one environment must not reach another: AWS Organizations, a log-archive account and a security tooling account.
- Guardrails nobody in an account can lift: SCPs and RCPs (no disabling of CloudTrail, GuardDuty or Config; region restrictions).
- Findings across every account and region in one place: delegated administrators for Security Hub, GuardDuty, Inspector and Access Analyzer.
- Rules for every repository, not one: organisation rulesets.

All four are in [Enterprise](../enterprise/README.md).

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (3 roots; aws 6.75.0, github 6.13.0; Terraform 1.17.3) | Valid |
| TFLint 0.66 (`terraform` preset `all`, AWS ruleset 0.50) | No issues |
| Trivy 0.77 `config`, with the workflow's `TF_VAR_*` (`scripts/lint-iac-vars/`) | No findings. Accepted inline with reasons: AWS-0089 for the state bucket (every read is a `kms:Decrypt` in the trail) and for the access-log bucket (a destination does not log itself), AWS-0132 (the access-log bucket uses SSE-S3), AWS-0162 (no CloudWatch Logs copy of the trail) |
| Checkov 3.4.15 | 95 passed, 0 failed, 14 skipped inline with reasons |
| `terraform test` | 33 passed: bootstrap 13, account 15, github 5 |
| actionlint, shellcheck, zizmor | Clean; `github-app` accepted inline on both App token steps (§8) |

**The tests were checked against regressions.** Each of these was introduced deliberately, made the test written for it fail, then was reverted:

1. `s3:BypassGovernanceRetention` no longer denied.
2. The account apply role trusting `main` instead of its environment.
3. The GitHub apply role given `ReadOnlyAccess`.
4. The GitHub role no longer confined to its state prefix.
5. `iam:PassRole` widened to every role.
6. Config delivering to the Object Lock archive.
7. The root-use rule removed.
8. The root-use rule matching the wrong finding type.
9. Security Hub's default standards turned back on.
10. The archive created without Object Lock.
11. Code scanning blocking only Critical alerts.
12. `security-gate` satisfiable by any app, not only GitHub Actions.
13. Access-log delivery accepted from any source bucket.
14. The access-log bucket encrypted with SSE-KMS.

**Not validated, and what to watch for on a first apply:**

- **IAM evaluation is not tested.** Mock providers check the policy documents, not what AWS allows. Expect `AccessDenied` if a service needs an action the policy lacks ([§7](#7-operating-it)). `aws iam simulate-principal-policy` on `terraform-apply-account` is a cheap first check.
- **AWS documentation could not be read from where this stack was written.** These facts are from memory, the provider's documentation and secondary sources:
  - CloudTrail's support for Object Lock buckets;
  - the exact Config and CloudTrail bucket policy statements;
  - the tagging of service-linked roles.

  Check them on the first apply. Config's refusal of an Object Lock bucket with default retention is from AWS's Config Developer Guide, as quoted in search results.
- **Existing services.** Already-enabled GuardDuty, Security Hub, Config, Inspector, or Config's service-linked role make the apply fail with "already exists". Adopt each with an `import` block.
- **Security Hub re-sends updated findings.** Until a finding's workflow status is set, each update is another email.
- **The `security` ruleset blocks merges** until the application's pipeline reports `security-gate` and CodeQL results. Apply it after the pipeline runs there.

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check (incl. Checkov SARIF), plans on pull requests, applies on `main`, `terraform-ok` |
| [`.github/workflows/_root.yml`](./.github/workflows/_root.yml) | Plan one root; apply the saved plan behind `infra-<scope>` |
| [`bootstrap/main.tf`](./bootstrap/main.tf) | OIDC provider, the three roles and their policies |
| [`bootstrap/state.tf`](./bootstrap/state.tf) | State bucket (adopted), its key, per-scope prefixes |
| [`bootstrap/github.tf`](./bootstrap/github.tf) | This repository's environments, variables and ruleset |
| [`bootstrap/locals.tf`](./bootstrap/locals.tf) | Scopes, subjects, the account names contract |
| [`account/trail.tf`](./account/trail.tf) | CloudTrail and its Object Lock archive |
| [`account/config.tf`](./account/config.tf) | AWS Config recorder, delivery channel and history bucket |
| [`account/access-logs.tf`](./account/access-logs.tf) | The access-log bucket, which records reads of the archive and the Config history |
| [`account/securityhub.tf`](./account/securityhub.tf) | Security Hub CSPM and its standards |
| [`account/detection.tf`](./account/detection.tf) | GuardDuty, Inspector, Access Analyzers |
| [`account/alerting.tf`](./account/alerting.tf) | Alert rules, topic, subscriptions |
| [`account/kms.tf`](./account/kms.tf) | Baseline key and its policy |
| [`account/main.tf`](./account/main.tf), [`account/budget.tf`](./account/budget.tf) | Account defaults, security contact, budget |
| [`account/terraform.tfvars`](./account/terraform.tfvars) | Baseline settings |
| [`github/main.tf`](./github/main.tf) | Dependabot and the `security` ruleset of the application repository |
| [`bootstrap/tests`](./bootstrap/tests/bootstrap.tftest.hcl), [`account/tests`](./account/tests/account.tftest.hcl), [`github/tests`](./github/tests/github.tftest.hcl) | Unit tests |
| [`.tflint.hcl`](./.tflint.hcl), [`.github/dependabot.yml`](./.github/dependabot.yml) | Linting, dependency updates |
