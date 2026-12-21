# DevSecOps · Enterprise — organisation-wide detection, a log archive nobody can edit, and guardrails no account can lift, as code

**What this is.** The Terraform code, owned by the security team, that extends security to every account of an AWS organisation and every repository of a GitHub organisation. It builds on [DevSecOps · Scale-up](../scaleup/README.md), which did the same for one account and one repository. It provides:

- one log archive nobody can edit;
- threat detection and posture checks, enrolled in every account automatically;
- organisation-wide rules that no account administrator can lift;
- a minimum standard for every repository.

**The problem it solves.** With many accounts and many teams, security cannot depend on each team turning things on. A new account may have no logging; an administrator of a compromised account could switch detection off or delete the evidence; data could be shared with outsiders; and one repository without code scanning is a gap in every audit. The security team also needs one place to see every finding, not one per account.

**How it works**, in five steps:

1. **Dedicated accounts.** A *log-archive* account holds the evidence; a *security* account runs the security services for everyone. The organisation's management account, which can do anything, is touched only by an administrator, never by CI.
2. **One archive nobody can edit.** Every API call of every account, and every account's configuration history, go to the log-archive account. The audit logs are under Object Lock in compliance mode: not even the root user can delete them before they expire.
3. **Detection everywhere, from one place.** The security account administers GuardDuty, Security Hub, Inspector, Access Analyzer and AWS Config for the whole organisation. Existing and new accounts are enrolled automatically, and high and critical findings are emailed to the security team.
4. **Rules no account can lift.** Organisation policies stop anyone, even an account's administrator, from disabling these services, touching the logs, leaving the organisation, creating IAM users or using another region. A data perimeter blocks access from outside the organisation, and public sharing of machine images and disk snapshots is blocked.
5. **A floor for every repository.** In GitHub, only allow-listed actions pinned to a commit may run, workflow tokens are read-only by default, and every default branch must pass the central security workflow and CodeQL.

**What you need:**

- an AWS organisation with a log-archive and a security account;
- an administrator with management-account access, for the bootstrap;
- GitHub Enterprise Cloud with Code Security, and a central security-workflow repository;
- a test organisational unit, to roll the rules out gradually (§6.6).

**What you get:**

- evidence for every account that no account administrator can destroy;
- every finding in one place;
- controls that a compromised account cannot switch off;
- the same minimum in every repository.

The infrastructure behind the [DevSecOps · Enterprise pipeline](../../../pipelines/devsecops/enterprise/README.md). The pipeline gates every change in every repository. This stack does the same for the estate those changes run in, across the whole AWS organisation and the whole GitHub organisation:

- **One log archive for the organisation**, in its own account:
  - every API call of every account, under S3 Object Lock in `COMPLIANCE` mode;
  - every account's configuration history.
- **Detection everywhere, run from one place.** A security tooling account is the delegated administrator of GuardDuty, Security Hub, Inspector, IAM Access Analyzer, AWS Config and StackSets. Every existing and new account is enrolled; every finding arrives there.
- **Guardrails nobody in an account can lift:**
  - SCPs keep anyone from disabling the security services, touching the logs, leaving the organisation, creating IAM users, or leaving the home region;
  - an RCP draws a data perimeter around the organisation;
  - an EC2 declarative policy blocks public AMIs and snapshots.
- **The GitHub organisation's floor:** actions pinned to a commit SHA and allow-listed; a read-only `GITHUB_TOKEN`; a ruleset on every default branch that requires the central security workflow and CodeQL results.
- **CI never holds management-account credentials.** Everything routine runs as a delegated administrator from the security account; what must happen in the management account is applied by a person.

It grows out of [DevSecOps · Scale-up](../scaleup/README.md): what that stack did for one account and one repository, this one does for every account and every repository. §3 marks what is new.

> **Status: statically validated.** Checks run:
> - formatted, and validated against the real `hashicorp/aws` 6.75 and `integrations/github` 6.13 schemas;
> - linted with TFLint;
> - scanned with Trivy and Checkov;
> - unit-tested with `terraform test` against mock providers, and the tests were themselves checked against nineteen deliberate regressions ([§10](#10-validation-and-known-limitations)).
>
> It has not been applied to a real organisation from this repository. [§10](#10-validation-and-known-limitations) lists what could not be verified and what to watch on a first apply.


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your organisation | §1, then §9 |
| See what gets created, and who applies it | §2 |
| Understand each resource and why it is configured that way | §3 |
| See exactly what the organisation policies deny | §3.4 |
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
| AWS (Amazon Web Services) organisation, management account, OU (organisational unit; plural OUs) | An organisation groups many AWS accounts. Its management account controls them all. OUs are folders of accounts that policies can be attached to. |
| Delegated administrator | An account allowed to run a security service for the whole organisation in place of the management account. Here, the security account. |
| IAM (Identity and Access Management) role, ARN (Amazon Resource Name), role chaining | A role is an identity with fixed permissions, assumed for a short time; an ARN is a resource's unique name. Role chaining: from one role, assuming another in a different account. |
| SCP (service control policy; plural SCPs) | An organisation policy that caps what anyone in an account may do, administrators included. |
| RCP (resource control policy; plural RCPs), data perimeter | An organisation policy that caps who may access the organisation's resources. Used here to refuse access from outside the organisation. |
| EC2 (Elastic Compute Cloud) declarative policy | An organisation policy that EC2 itself enforces, here blocking public sharing of machine images and disk snapshots. |
| CloudTrail, organisation trail, S3 (Simple Storage Service) Object Lock COMPLIANCE (compliance) mode | CloudTrail records every API call; an organisation trail does so for every account. Object Lock in compliance mode makes S3 refuse deletion until the date, for everyone, root included. |
| AWS Config, StackSet, aggregator | Config records every resource's configuration history. A StackSet installs the Config recorder in every account; the aggregator shows them all in one place. |
| Security Hub CSPM (cloud security posture management), central configuration | AWS's service that scores accounts against standards and gathers every finding; central configuration sets it once for the organisation. |
| GuardDuty, Amazon Inspector, IAM Access Analyzer | Threat detection; vulnerability rescanning of deployed images, machines and functions; and reports of access shared outside the organisation or never used. |
| EventBridge, SNS (Simple Notification Service), SQS (Simple Queue Service) | EventBridge routes findings by rules and SNS emails them. SQS is a queue service, one of those the data perimeter covers. |
| KMS (Key Management Service), TLS (Transport Layer Security) | KMS holds encryption keys, here the log key; TLS encrypts connections. |
| S3, ACL (access control list; plural ACLs) | S3 stores the logs; ACLs are an older permission system, disabled. |
| Amazon ECR (Elastic Container Registry), ECS (Elastic Container Service), EKS (Elastic Kubernetes Service), EBS (Elastic Block Store) | AWS's image registry, container services and disks, covered by the detection and the policies. |
| FSBP (AWS Foundational Security Best Practices), CIS (Center for Internet Security) benchmark | The two standards Security Hub checks every account against. |
| AI (artificial intelligence) opt-out policy | Another organisation policy type, which the security account is deliberately not allowed to manage. |
| Control Tower control (CT.EC2.PV.7) | An AWS Control Tower control, cited in §10 as the source of the snapshot-blocking syntax. |
| HCL (HashiCorp Configuration Language) | The language Terraform files are written in; the policies are written in it rather than as separate JSON files (§8). |
| SIEM (security information and event management) | A tool that collects and correlates security logs, mentioned as a next step. |
| GitHub Enterprise Cloud, organisation ruleset, `GITHUB_TOKEN` | GitHub's top plan, which allows rules over every repository of the organisation. `GITHUB_TOKEN` is the token each workflow run receives; read-only by default here. |
| Pinned to a commit SHA (Secure Hash Algorithm) | An action identified by the fingerprint of one exact commit, which cannot be moved, instead of a version name. |
| GitHub App | An app installed with chosen permissions; Terraform uses one to change the GitHub organisation's settings. |
| CODEOWNERS (the code owners file) | A GitHub file naming who must approve changes to each path. |
| SARIF (Static Analysis Results Interchange Format) | The file format scanners use to send findings to GitHub code scanning; Checkov's results go there. |
| Severity levels HIGH (high) and CRITICAL (critical) | Security Hub's two most serious levels; findings at these levels are emailed. |
| VPC (Virtual Private Cloud) endpoint | A private connection from a network to an AWS service; part of a possible future data perimeter (§10). |

## 1. Who this is for

| Aspect | Detail |
|---|---|
| Organisation | Several hundred engineers or more, many teams, a security team with its own on-call |
| Cloud | An AWS organisation with many accounts (per team, per environment), as in [DevOps · Enterprise](../../devops/enterprise/README.md) |
| Repositories | Many, across one GitHub organisation; a central repository holding the organisation's security workflow; this one, owned by the security team |
| GitHub | GitHub Enterprise Cloud, with GitHub Code Security on every repository that the ruleset covers |
| Wants | Detection and evidence for every account without asking each team; controls a compromised account administrator cannot switch off; one place to see every finding; the same floor in every repository |
| Must accept | One home region (a second region is a deliberate extension, [§10](#10-validation-and-known-limitations)); an RCP that cuts off unplanned cross-organisation access; a ruleset that blocks merges in repositories without CodeQL results |

## 2. Infrastructure at a glance

```mermaid
flowchart LR
  subgraph Repo["Security repository"]
    tf["terraform.yml<br/>plan → review → apply"]
    envs["infra-log-archive · infra-security<br/>infra-organization · infra-github"]
  end
  subgraph Mgmt["Management account (administrator only)"]
    org["Organization<br/>policy types · trusted services"]
    deleg["Delegated administrators<br/>delegation policy"]
    trail["Organisation trail"]
    mrec["Config recorder"]
  end
  subgraph Sec["Security account (delegated administrator)"]
    roles["OIDC · terraform-plan<br/>terraform-apply-*"]
    gd["GuardDuty"]
    sh["Security Hub CSPM<br/>central configuration"]
    insp["Inspector"]
    aa["Access Analyzer<br/>organisation zone"]
    ss["StackSet config-recorder"]
    agg["Config aggregator"]
    pol["SCPs · RCP · EC2 policy"]
    eb["EventBridge"] --> sns["security-alerts"]
  end
  subgraph LA["Log-archive account"]
    archive["Audit archive<br/>Object Lock COMPLIANCE"]
    hist["Config history"]
    key["Log key"]
  end
  subgraph Members["Every member account"]
    rec["Config recorder"]
    det["Detectors, scans<br/>(enrolled automatically)"]
  end
  people(["Security team"])
  tf --> envs --> roles
  roles --> gd & sh & insp & aa & ss & agg & pol
  roles -. "chains to" .-> LA
  ss --> rec
  trail --> archive
  rec & mrec --> hist
  gd & insp & aa --> sh
  det --> gd & sh & insp
  pol -. "attached to root" .-> Members
  sh -- "HIGH · CRITICAL" --> eb
  gd -- "root use" --> eb
  sns --> people
```

| Root | Applied by | Where | Resources |
|---|---|---|---|
| `bootstrap` | An administrator, twice at setup, then whenever an identity, a gate or a delegation changes | Management account, plus the security and log-archive accounts through `OrganizationAccountAccessRole` | The organisation (adopted), its policy types and trusted services; centralised root access; every delegated administrator and the delegation policy; the organisation trail; the management account's Config recorder; the state bucket (adopted) and its key; the OIDC provider; every CI role; the Config aggregator's role; this repository's environments, variables and ruleset |
| `log-archive` | `terraform.yml`, environment `infra-log-archive` | Log-archive account, by role chaining from the security account | The log key; the audit archive (Object Lock); the Config history bucket |
| `security` | `terraform.yml`, environment `infra-security` | Security account, as delegated administrator | GuardDuty, Security Hub central configuration, Inspector, both organisation analyzers, the Config recorder StackSet and the aggregator, alert routing |
| `organization` | `terraform.yml`, environment `infra-organization` | Security account, as delegated policy administrator | Three SCPs, one RCP, one EC2 declarative policy, and their attachments |
| `github` | `terraform.yml`, environment `infra-github` | The GitHub organisation, through an App token | Actions allow-list and SHA pinning, workflow token defaults, the organisation ruleset `security-baseline` |

## 3. Resource walkthrough

### 3.1 `bootstrap`: the organisation, identities and gates, applied by a person

**The organisation** (`main.tf`). Adopted with an `import` block and protected by `prevent_destroy`:

- **Policy types:** `SERVICE_CONTROL_POLICY`, `RESOURCE_CONTROL_POLICY` and `DECLARATIVE_POLICY_EC2`.
- **Trusted access** for the ten service principals the security services need, plus `extra_service_access_principals`. This is the list the organisation already trusts: anything missing from it would be removed on the first apply.
- **Centralised root access** (`RootCredentialsManagement`, `RootSessions`). Member accounts have no root password or access keys; root-only tasks are short sessions started from the management account.

**New:** this stack manages an organisation, not an account.

**Delegations** (`main.tf`). The security account becomes the delegated administrator of:

- GuardDuty, Security Hub and Inspector, through their own APIs;
- Access Analyzer, AWS Config and StackSets, through AWS Organizations.

A **resource-based delegation policy** lets the security account:

- read the organisation's structure;
- create, change, attach and detach **only** SCPs, RCPs and EC2 declarative policies.

The policy follows AWS's documented pattern, `StringLikeIfExists` on `organizations:PolicyType`, with Attach and Detach granted explicitly. The security account can never touch backup, tag or AI opt-out policies, accounts, OUs or the organisation's settings.

CloudTrail is deliberately **not** delegated ([§8](#8-design-decisions-and-trade-offs)).

**The organisation trail** (`trail.tf`). Multi-region, global services, log file validation, every management event of every account. It writes to `log-archive`'s archive and key.

It is created on the **second** bootstrap apply (`log_archive_ready = true`), because the archive must exist first. It belongs to the management account, so it is applied by an administrator: [§8](#8-design-decisions-and-trade-offs) explains the provider bug behind this choice.

**The management account's Config recorder** (`management.tf`). StackSets never deploy to the management account, so bootstrap records it, with the same role name, settings and destination as every member account. Also on the second apply.

**State** (`state.tf`). As in Scale-up, but in the **security account**, with one prefix per scope (`log-archive/`, `security/`, `organization/`, `github/`). The bucket policy denies each apply role every prefix but its own.

**Identities** (`roles.tf`). GitHub's OIDC provider exists in the security account only. Every role is under `/terraform/`, with one-hour sessions:

| Account | Role | Trusted by | Permissions |
|---|---|---|---|
| Security | `terraform-plan` | `…:pull_request`, `…:ref:refs/heads/main` | `ReadOnlyAccess`; read every state, write `*.tflock` only; assume log-archive's `terraform-plan` |
| Security | `terraform-apply-log-archive` | `…:environment:infra-log-archive` | Its state; assume log-archive's `terraform-apply`. Nothing else in the security account |
| Security | `terraform-apply-security` | `…:environment:infra-security` | `ReadOnlyAccess`; its state; the security services (below) |
| Security | `terraform-apply-organization` | `…:environment:infra-organization` | `ReadOnlyAccess`; its state; Create/Update/Delete/Attach/Detach/Tag policies. The delegation policy is the outer limit |
| Security | `terraform-apply-github` | `…:environment:infra-github` | Its state, nothing else in AWS |
| Log archive | `terraform-plan` | Security `terraform-plan` only | `ReadOnlyAccess` |
| Log archive | `terraform-apply` | Security `terraform-apply-log-archive` only | The two log buckets and the log key; denied deleting logs, bypassing locks or deleting buckets |
| Security | `config-aggregator` | `config.amazonaws.com`, this account | `AWSConfigRoleForOrganizations` |

`terraform-apply-security`'s policy (`local.security_statements`):

| Grant | Scope |
|---|---|
| `guardduty:*`, `securityhub:*`, `inspector2:*`, `config:*` | `*`: no resource-level permissions for most of their configuration actions |
| `access-analyzer:*` | The two analyzers |
| `cloudformation:*` | The `config-recorder` StackSet and its instances, in any account (service-managed StackSets live in the management account) |
| `events:*`, `sns:*` | The two alert rules, the `security-alerts` topic |
| `kms:*` on keys, alias management | This account's keys; `alias/security-alerts`. Denied administering the state key (`NotTheStateKey`) |
| `iam:PassRole` | `config-aggregator`, to `config.amazonaws.com` only |
| `iam:CreateServiceLinkedRole` | Five named AWS services |

**No CI role can create an IAM user, role or policy**, in any account; a test asserts it across every policy. Roles the stack needs (`config-aggregator`, the Config recorder's role in each account) are created by bootstrap or by the StackSet, never by a CI role.

**Gates** (`github.tf`). As in Scale-up, with four environments. Two changes:

- `main` needs **two** approvals, one of them from a **code owner** (`.github/CODEOWNERS`: the security team; the platform team as well for `bootstrap/`, `organization/`, `github/` and the workflows).
- The variables are `AWS_REGION`, `ACCOUNTS` (JSON), `ORGANIZATION_ID`, `TF_STATE_BUCKET`, `TF_PLAN_ROLE_ARN`, and the two Apps' client IDs.

### 3.2 `log-archive`: where the evidence lives

| Resource | Setting |
|---|---|
| `aws_kms_key.logs` (`alias/org-audit-logs`) | Rotation. Policy: this account administers it; CloudTrail encrypts **for the organisation trail only** (`aws:SourceArn`); every account's Config recorder role encrypts; the security account decrypts and describes, nothing more |
| `aws_s3_bucket.archive` (`org-audit-archive-<log-archive>`) | **Object Lock `COMPLIANCE`, 365 days by default**: nobody, not even this account's root user, can delete a log or shorten its lock before it expires. Versioned, KMS with a Bucket Key, expiry after 400 days, TLS only |
| Archive policy | The organisation trail writes under `AWSLogs/<management>/` and `AWSLogs/<organization-id>/`, the two prefixes AWS documents for organisation trails, with `aws:SourceArn` = the trail. The security account reads. Nobody else is granted anything |
| `aws_s3_bucket.config` (`org-config-history-<log-archive>`) | Versioned, KMS, expiry, TLS only. No Object Lock: AWS Config cannot deliver to a bucket with a default retention |
| History policy | **Each account's recorder role writes only its own account's prefix** (`AWSLogs/${aws:PrincipalAccount}/Config/*`), and only if the role is called `org-config-recorder` **and** belongs to the organisation (`aws:PrincipalOrgID`). AWS Config's service principal is granted nothing ([§8](#8-design-decisions-and-trade-offs)) |

**New:** a separate account, `COMPLIANCE` by default, organisation-wide writers.

The `log-archive` root runs as **log-archive's own roles**, reached by chaining from the security account's role. The provider uses a fixed AWS profile, `log-archive`, which the workflow writes with the right role for each job ([§8](#8-design-decisions-and-trade-offs)).

### 3.3 `security`: detection for every account, from one place

**GuardDuty** (`guardduty.tf`):

- the delegated administrator's detector;
- `auto_enable_organization_members = "ALL"`: every existing and new account;
- every protection plan that can be set organisation-wide, for every account: Runtime Monitoring with GuardDuty-managed agents on EKS, ECS Fargate and EC2, and AI Protection (Bedrock and SageMaker model invocations). AI Analyst, a preview, can only be set per account and stays off;
- the same plans on the security account's own detector;
- the **management account** enrolled explicitly as a member: auto-enable does not cover it. Its address comes from the organisation, not from a variable.

**Security Hub CSPM, central configuration** (`securityhub.tf`):

- A finding aggregator (`NO_REGIONS`: the region SCP allows one region).
- The organisation set to `CENTRAL` configuration, which requires auto-enable off.
- One configuration policy: Security Hub on, **FSBP v1.0.0** and **CIS v3.0.0**, no control disabled.
- The policy associated with the **organisation root**.

Every account, the management account included, is enabled with those standards, and **member accounts cannot change it**. Accounts that join get it automatically.

**Inspector** (`inspector.tf`). The organisation configuration auto-enables EC2, ECR and Lambda scanning for new accounts. An enabler covers every **active** account that exists today, the management account included; suspended accounts are skipped.

**Access Analyzer** (`analyzers.tf`). Both analyzers take the **organisation** as their zone of trust (`ORGANIZATION`, `ORGANIZATION_UNUSED_ACCESS`). Sharing inside the organisation is not a finding; sharing outside it is.

**AWS Config** (`config.tf`, `templates/config-recorder.yaml`):

- A **service-managed StackSet**, run by the security account as delegated administrator (`call_as = "DELEGATED_ADMIN"`). It targets the organisation root with auto-deployment, so every member account gets the recorder now and when it joins.
- The template creates, in each account:
  - the `org-config-recorder` role (`AWS_ConfigRole`, plus writing its own account's prefix and using the log key);
  - a recorder of every supported resource type, global ones included, continuously;
  - a delivery channel to the log archive.

  CloudFormation starts the recorder once its delivery channel exists.
- An **organisation aggregator** over every region, using bootstrap's role: one query surface for every account's resources and compliance.

**New:** Scale-up recorded with Config's service-linked role. Here each account has a role, because only a role can be named in an organisation-wide bucket policy.

**Alerting** (`alerting.tf`, `kms.tf`). Scale-up's two rules, now fed by the whole organisation:

- Security Hub aggregates every account's findings in the delegated administrator.
- GuardDuty's administrator receives every member's findings.

So `securityhub-findings` (HIGH/CRITICAL, `NEW`, `ACTIVE`) and `root-credential-use` cover every account.

### 3.4 `organization`: guardrails no account can lift

Attached to the organisation root, or to `policy_targets` during a rollout. SCPs and RCPs never bind the management account; nothing runs there but the organisation itself.

| Policy | Type | What it denies |
|---|---|---|
| `protect-security-baseline` | SCP | Stopping, changing or hiding CloudTrail, Config, GuardDuty, Security Hub, Access Analyzer (including archive rules) and Inspector. Changing roles under `/terraform/`, `org-config-recorder`, `config-aggregator`, or GitHub's OIDC provider. Changing the log buckets' policy, versioning, lifecycle, lock or encryption. Disabling, re-keying or deleting the log key (matched by alias). **Exempt:** `role/terraform/*`, `role/stacksets-exec-*` and the break-glass `OrganizationAccountAccessRole`. Nobody else can create a role under `/terraform/`, so the exemption cannot be claimed |
| `guardrails` | SCP | Leaving the organisation (no exemption at all). Creating IAM users, access keys or console passwords. Launching an instance without IMDSv2. Creating or launching an unencrypted volume. Changing the S3 account public access block. The IAM-user and S3 denials exempt the break-glass role |
| `region-restriction` | SCP | Every action outside `region`, except global services (`global_service_actions`) and the break-glass role |
| `data-perimeter` | RCP | On S3, KMS, SQS, Secrets Manager, ECR, DynamoDB, CloudWatch Logs, Cognito, SNS, EventBridge and the other RCP-supported services, plus `sts:AssumeRole`: any principal **outside the organisation** (unless the resource is tagged `dp:exclude:identity=true` or the account is in `trusted_external_accounts`); any AWS service acting **for another organisation** (the confused deputy); any request **without TLS** |
| `ec2-baseline` | EC2 declarative | Public sharing of AMIs (`block_new_sharing`) and EBS snapshots (`block_all_sharing`), enforced by EC2 itself, with a message pointing to the security team |

The RCP's statements and service list follow AWS's own [data perimeter policy examples](https://github.com/aws-samples/data-perimeter-policy-examples). The tests assert:

- every SCP and RCP fits in 5,120 characters;
- the guardrails only deny;
- the exemptions are exactly the three above;
- every security service is protected.

**New:** Scale-up had none of this; an account administrator could switch off anything there.

### 3.5 `github`: the GitHub organisation's floor

| Resource | Setting |
|---|---|
| `github_actions_organization_permissions` | Actions in every repository, but only GitHub's own and `allowed_action_patterns`: by default, the outside actions the DevSecOps · Enterprise pipeline and this stack's workflow use (Anchore, Docker, Sigstore, Trivy, AWS credentials, Terraform, TFLint). **Every action pinned to a full commit SHA** (`sha_pinning_required`). "Verified creator" is not treated as an allow list |
| `github_actions_organization_workflow_permissions` | `GITHUB_TOKEN` **read-only** by default; workflows can never approve a pull request |
| `github_organization_ruleset.security_baseline` | Every repository's default branch (minus `excluded_repositories`), **no bypass actors**: no deletion, no force push, a pull request with one approval from someone who did not push last; **the central security workflow required** (`required_workflow`), run from `main` of its repository whatever the repository's own workflows do; **CodeQL results required**, high alerts and errors blocking |

This is Scale-up's per-repository `security` ruleset, made organisation-wide. Teams keep their own rulesets on top: GitHub enforces the union.

It is the last step of the pipeline's rollout, "Centralise": its reusable workflows move to a central repository, and an organisation-level required-workflow ruleset enforces them ([DevSecOps · Enterprise pipeline](../../../pipelines/devsecops/enterprise/README.md)).

Two GitHub rules shape the central workflow (GitHub Docs, "Troubleshooting rules"):

- **No CodeQL inside it.** A workflow required by a ruleset cannot use `github/codeql-action/init` or `analyze`, even through a reusable workflow it calls; only `upload-sarif` is allowed. CodeQL therefore runs in each repository, through the organisation's code security configuration (default setup) or the pipeline's own `devsecops.yml`. The `required_code_scanning` rule above, not the workflow, is what blocks a merge on its results.
- **Creation is not blocked.** A required workflow has no pull request to run on when a repository or a branch is created, so GitHub would refuse the creation. `do_not_enforce_on_create` allows it; merges still need the workflow.

The central repository's `.github/workflows/security.yml` is yours to write from the pipeline's stages, without CodeQL. This catalogue does not ship it. Until it exists, do not apply this root: the ruleset would require a workflow that cannot run, and every merge would wait.

## 4. Security model

**What stops a bad change:**

1. Changes live in the security repository. Its `main` needs **two** reviews, one by a code owner, and `terraform-ok`. No bypass list.
2. Pull requests show all four plans, made with read-only roles and the read-only App.
3. On `main`, each root is planned again, read-only. The apply job applies **that saved plan file**, after a security reviewer (not the one who started the run) approves `infra-<scope>`.
4. Even then, each apply role is confined:
   - **organization:** SCPs, RCPs and EC2 declarative policies only, enforced by the **delegation policy** in the management account, which no CI role can change;
   - **security:** security services only, and no IAM principal creation;
   - **log-archive:** cannot delete a log, bypass a lock or delete a bucket. The `COMPLIANCE` lock holds even against that account's root user.
5. **Nothing CI runs as exists in the management account.** The organisation, its delegations, the trail and every CI role are bootstrap's: a compromised workflow cannot widen its own access.
6. **The baseline protects itself.** The SCP denies every member account, including its administrators, the means to switch the security services off or touch the roles that run them.

**What is recorded:** every API call of every account in the locked archive; every configuration change of every account; every apply as a run with an approval; CloudTrail session names `tf-apply-<scope>-<run_id>` and `tf-apply-log-archive-<run_id>`.

**Residual risks, stated plainly:**

| Risk | Why it remains | Mitigation |
|---|---|---|
| A reviewed, approved change weakens a guardrail or detection | The apply roles must manage them | Two reviews, a code owner, an environment approval; the plan shows it; the change is in the locked archive |
| The break-glass role is exempt from the protection SCP | Administrators need a way to repair a broken baseline | It can only be assumed from the management account; every use is in the archive. Alert on `AssumeRole` of `OrganizationAccountAccessRole` if your team needs it (not included) |
| `role/stacksets-exec-*` is exempt | StackSets deploys the recorder through it | Only StackSets can assume it. The name pattern is unconfirmed ([§10](#10-validation-and-known-limitations)) |
| The management account is outside every SCP and RCP | AWS design | Nothing runs there but bootstrap, applied by a person; GuardDuty, Security Hub, Inspector and Config cover it |
| `guardduty:*`, `securityhub:*`, `inspector2:*`, `config:*` on `*` | No resource-level permissions | Confined to security services, in the security account only |
| One region | Detection is regional; a second region needs per-region providers and delegations | The region SCP keeps workloads in the covered region |
| An App private key leaks | Keys are long-lived | The plan App is read-only; the apply App's key is an environment secret behind a reviewer. Rotate yearly |

## 5. Repository contract

**This repository:**

| Path | Purpose |
|---|---|
| `bootstrap/`, `log-archive/`, `security/`, `organization/`, `github/` | The five roots |
| `*/terraform.tfvars` | Reviewed settings, no secrets (bootstrap's is ignored: it holds the administrator's identifiers, `terraform.tfvars.example` documents it) |
| `.github/CODEOWNERS` | Security team everywhere; platform team as well for bootstrap, organisation and GitHub guardrails, and the workflows |
| `.github/workflows/terraform.yml`, `_root.yml` | The workflow |
| Secrets `GH_PLAN_APP_KEY` (repository), `GH_APPLY_APP_KEY` (environment `infra-github`) | The two Apps' private keys |

**Every other repository** must, for its default branch to accept merges:

- be covered by the organisation's Code Security configuration and run CodeQL;
- pass the central security workflow, the [DevSecOps · Enterprise pipeline](../../../pipelines/devsecops/enterprise/README.md);
- use only allow-listed actions, pinned by SHA.

## 6. One-time setup

### Values to replace

The values committed in this example are not yours. Each one ends with an `# EXAMPLE` comment, and `.github/CODEOWNERS` names the placeholder organisation `@ORG`. Replace the value, then delete the comment. Until every one is gone, the apply job stops at its first step, **No example values left**, before it asks for any credential, and prints the lines that remain.

| File | Values | Where to find yours |
|---|---|---|
| `.github/CODEOWNERS` | `@ORG` and the team names | Your organisation's login, and its team slugs: `gh api orgs/<org>/teams --jq '.[].slug'` |
| `github/terraform.tfvars` | `required_workflow.repository_id`; `excluded_repositories` | `gh api repos/<org>/security-workflows --jq .id`; the name of this repository |
| `security/terraform.tfvars` | `log_key_id`; `alert_emails` | §6.4: the part of the log archive's `log_key_arn` output after `key/`; your security team's addresses |
| `bootstrap/terraform.tfvars` (copied from `bootstrap/terraform.tfvars.example`, §6.3) | The bootstrap inputs | §6.3. An administrator applies bootstrap by hand, so the apply job's check does not cover this file: review it before `terraform apply`. |


**Prerequisites:**

- an AWS organisation with all features;
- a **security** account and a **log-archive** account, created through AWS Organizations, so that `OrganizationAccountAccessRole` exists in both;
- administrator credentials in the management account;
- a GitHub organisation owner;
- Terraform 1.17.

### 6.1 State bucket (security account)

```bash
aws s3api create-bucket --bucket "tfstate-security-222222222222" --region ca-central-1 --create-bucket-configuration LocationConstraint=ca-central-1
```

Run it with credentials for the security account, for example a profile that assumes `OrganizationAccountAccessRole` there.

### 6.2 Two GitHub Apps, and the organisation's security configuration

| App | Permissions | Installed on | Credentials |
|---|---|---|---|
| `security-reader` | Organisation Administration: **read**; Repository Administration and Metadata: read | The organisation | Client ID → `github_apps.plan_client_id`; private key → **repository** secret `GH_PLAN_APP_KEY` |
| `security-writer` | Organisation Administration: **read and write**; Repository Administration: read and write; Metadata: read | The organisation | Client ID → `github_apps.apply_client_id`; private key → secret `GH_APPLY_APP_KEY` of the **`infra-github` environment**, once bootstrap has created it |

Then, as an organisation owner, in *Settings → Advanced Security → Configurations*, apply a configuration enabling **GitHub Code Security** and **Secret Protection** to every repository. Create the central security workflow's repository; note its ID for `github/terraform.tfvars`.

### 6.3 Bootstrap, first apply (an administrator, management account)

```bash
cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars
```

Fill in the three accounts, the organisation ID, the bucket, this repository, the reviewers' team ID, the Apps' client IDs and **every service the organisation already trusts**:

```bash
aws organizations list-aws-service-access-for-organization
```

```bash
cd bootstrap
```

```bash
terraform init -backend-config="bucket=tfstate-security-222222222222" -backend-config="region=ca-central-1" -backend-config='assume_role={role_arn="arn:aws:iam::222222222222:role/OrganizationAccountAccessRole"}'
```

```bash
GITHUB_TOKEN="$(gh auth token)" terraform apply
```

Read the plan: the organisation's trusted services, policy types and delegations change here. Then add `GH_APPLY_APP_KEY` to the `infra-github` environment.

### 6.4 Log archive

Open a pull request (any change, for example the `log_lock` mode). Merge it; approve `infra-log-archive`.

Then copy the key ID from the `log_key_arn` output (the part after `key/`) into `security/terraform.tfvars` as `log_key_id`.

To run the root locally, define the profile the provider uses:

```ini
[profile log-archive]
role_arn = arn:aws:iam::333333333333:role/terraform/terraform-plan
source_profile = <a profile for terraform-plan in the security account>
```

Try the stack out with `log_lock = { mode = "GOVERNANCE", days = 1 }`. **A `COMPLIANCE` lock cannot be shortened or removed by anyone for the logs already written.**

### 6.5 Bootstrap, second apply

Set `log_archive_ready = true` and apply bootstrap again. This creates:

- the organisation trail;
- the management account's Config recorder.

### 6.6 Security services, guardrails, GitHub

1. Fill in `security/terraform.tfvars` (alert addresses) and `github/terraform.tfvars` (the central workflow's repository ID).
2. **Roll the guardrails out gradually:** set `policy_targets = ["ou-…"]` to a test OU in `organization/terraform.tfvars` first. Watch for denials:
   - CloudTrail `errorCode` `AccessDenied` with an SCP or RCP in the message;
   - Access Analyzer's external findings, which show what is shared outside the organisation today.

   Then remove `policy_targets` to attach to the root.
3. Merge; approve each environment. The `security` job waits for `log-archive`.
4. Confirm the SNS subscriptions. Expect Security Hub's first organisation-wide scores within a day.

## 7. Operating it

| Task | How |
|---|---|
| Change a setting | Pull request → read the plans → two reviews → merge → approve each `infra-*` environment after reading its plan again |
| A new account | Nothing to do: GuardDuty, Security Hub, Inspector and the Config StackSet enrol it, and the guardrails apply. Inspector's enabler adds it to the explicit list on the next `security` apply |
| Triage an alert | Security Hub in the security account, `region`. Set the workflow status; it stops being re-sent |
| Share a resource outside the organisation | Tag it `dp:exclude:identity=true` in a reviewed change of the owning account, or add the partner account to `trusted_external_accounts` |
| Allow another action | Add its `owner/repo@*` to `allowed_action_patterns`; workflows must still pin it by SHA |
| Exempt a repository from the floor | Add it to `excluded_repositories`, with the reason in the pull request |
| Repair a broken baseline in an account | Assume `OrganizationAccountAccessRole` from the management account (break-glass, logged), fix, then let Terraform reconcile |
| An approval timed out | Re-run the workflow on `main` |
| A plan fails with `AccessDenied` | The change needs an action outside the role's policy or the delegation policy; extend it in bootstrap deliberately |

## 8. Design decisions and trade-offs

| Decision | Alternative | Why |
|---|---|---|
| The organisation trail managed by bootstrap from the management account | Created by the security account as CloudTrail's delegated administrator | With the AWS provider 6.75, a delegated administrator's create succeeds in AWS, but the provider's read-back fails with "Account number does not match caller's account" and taints the trail ([hashicorp/terraform-provider-aws#51505](https://github.com/hashicorp/terraform-provider-aws/issues/51505), open). The provider's documentation also says organisation trails belong in the management account. The trail changes rarely; an administrator applying it is the price of a create that works |
| CI never in the management account | A management-account role for CI | A workflow that can change the organisation can change the guardrails that bind it. Delegation gives the security account exactly what it needs, and the delegation policy is out of its reach |
| A role per account for Config, not the service-linked role | Config's service-linked role, as in Scale-up | AWS's Config Developer Guide: when Config delivers as its service principal, organisation conditions do not work, and it recommends IAM roles with `aws:PrincipalOrgID` for many accounts delivering to one bucket. Each role writes only its own account's prefix |
| Recorder roles keep `s3:PutObjectAcl` (own prefix, `bucket-owner-full-control` only) | Drop it to clear Semgrep's `no-iam-resource-exposure` alert | Required, not optional. Config uploads with `x-amz-acl: bucket-owner-full-control`; the [S3 `PutObject` reference](https://docs.aws.amazon.com/AmazonS3/latest/API/API_PutObject.html) says that to set the object's ACL in a `PutObject` request "you must have the `s3:PutObjectAcl`", and the [Config Developer Guide's IAM-role policy](https://docs.aws.amazon.com/config/latest/developerguide/iamrole-permissions.html) grants exactly this pair with this condition. A bucket with ACLs disabled [still accepts uploads carrying that ACL](https://docs.aws.amazon.com/AmazonS3/latest/userguide/about-object-ownership.html), so the header (and the permission) stay. The rule matches the action name alone, ignoring `Resource` and `Condition`; here the grant covers only the role's own prefix and only the ACL that gives the archive's account control, and the bucket disables every other ACL. The alert is closed in code scanning as a reviewed false positive, with this reasoning: rewriting the policy to dodge the pattern, or an inline suppression, would hide the decision instead of recording it |
| No grant to Config's service principal on the history bucket | Grant it as a fallback | Config falls back to its service principal when the role fails; a grant would let any account's Config write anywhere in the bucket. A failed delivery shows in Config's status instead |
| Object Lock `COMPLIANCE` by default | `GOVERNANCE`, as in Scale-up | The archive's account is separate and only bootstrap's roles reach it; the remaining risk is an administrator with bypass rights. Trying the stack out in `GOVERNANCE` is documented ([§6.4](#64-log-archive)) |
| Security Hub **central** configuration | Local configuration per account | One policy decides for every account; members cannot unsubscribe a standard |
| `log-archive` reached by a profile name | `assume_role` with the role ARN in the provider | A saved plan records the provider's settings. With an ARN, the reviewed plan would carry the plan role into the apply job, which may not assume it. A profile name is the same in both jobs, and each job writes it with its own role |
| One home region | Every region | Each regional service needs a provider and a delegation per region. A region the SCP denies cannot be used, so it does not need detection |
| RCP limited to the services AWS supports | A wider list | An RCP naming an unsupported service is rejected; the list is AWS's own |
| Root-user deny left out of the SCPs | Deny every action by `root` | Centralised root sessions are root sessions: a blanket deny would block the root tasks it exists for. Member accounts have no root credentials to misuse |
| IMDSv2 in the SCP, not an EC2 declarative policy | A declarative `instance_metadata_defaults` | Its attribute syntax could not be confirmed from where this stack was written; the SCP condition key `ec2:MetadataHttpTokens` is well established |
| Policy content as HCL locals | JSON template files | The tests assert the exact documents, sizes and exemptions AWS receives |

## 9. Beyond this tier

This is the catalogue's last DevSecOps tier. What organisations add next:

- **A second region:** per-region providers in `bootstrap` (delegations) and `security`, the Security Hub aggregator linking them, StackSet instances per region, the region SCP widened.
- **A SIEM or security data lake:** Security Lake fed from the archive, or a subscription to the `security-alerts` topic.
- **Automated response:** EventBridge rules invoking remediation (quarantining an instance on a high-severity GuardDuty finding), reviewed like this stack.
- **Network perimeter:** the network statements of AWS's data perimeter examples (`aws:SourceVpc`, VPC endpoint policies), once VPC endpoints are standard.

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (5 roots; aws 6.75.0, github 6.13.0; Terraform 1.17.3) | Valid |
| TFLint 0.66 (`terraform` preset `all`, AWS ruleset 0.50) | No issues |
| Trivy 0.77 `config` | No findings. Accepted inline with reasons: AWS-0089 ×3 (no access logs for the state, archive and history buckets), AWS-0162 (no CloudWatch Logs copy of the trail) |
| Checkov 3.4.15 | 118 passed, 0 failed, 11 skipped inline with reasons |
| `terraform test` | 55 passed: bootstrap 21, log-archive 7, security 10, organization 11, github 6 |
| actionlint, shellcheck, zizmor | Clean; `github-app` accepted inline on both App token steps |

**The tests were checked against regressions.** Each of these was introduced deliberately, made a test fail, then was reverted:

1. An apply role also trusting pull requests.
2. `s3:BypassGovernanceRetention` no longer denied on the log buckets.
3. `iam:PassRole` on every role.
4. `iam:CreateRole` slipped into the security role.
5. The delegation policy widened to backup policies.
6. Self-review allowed on the environments.
7. The trail allowed to write anywhere in the archive.
8. Any organisation role allowed to write Config history.
9. The security account allowed to manage the log key.
10. GuardDuty enabled for new accounts only.
11. The Security Hub policy associated with one account instead of the root.
12. Suspended accounts sent to Inspector.
13. Suppressed findings still paging.
14. The SCP exemption widened to every role.
15. Roles under `/terraform/` creatable by anyone.
16. IMDSv1 allowed.
17. `ec2:*` exempted from the region restriction.
18. SHA pinning off.
19. Workflows allowed to approve pull requests.

The first run found one gap, (13): the alert pattern's workflow status was not asserted. The test was added before shipping.

**Not validated, and what to watch for on a first apply:**

- **IAM and Organizations evaluation is not tested.** Mock providers check documents, not what AWS allows. Before anything else:
  - `aws iam simulate-principal-policy` on the apply roles;
  - a test OU for the guardrails ([§6.6](#66-security-services-guardrails-github)).
- **AWS documentation could not be read from where this stack was written** (docs.aws.amazon.com was not reachable). These are from other sources:

  | Fact | Source |
  |---|---|
  | AWS Config bucket and key permissions, and the role recommendation | The archived Config Developer Guide on GitHub (`awsdocs/aws-config-developer-guide`) |
  | Organisation trail prefixes; the delegation policy pattern | The CloudTrail and Organizations guides, as quoted in search results |
  | The RCP | `aws-samples/data-perimeter-policy-examples` |
  | Image block syntax | The provider's acceptance tests |
  | Snapshot block syntax | Control Tower control CT.EC2.PV.7 |
  | Security Hub enabling itself in the delegated administrator under central configuration; CloudFormation starting the recorder | Search results quoting AWS documentation |
  | `global_service_actions` | Adapted from memory of AWS's region-restriction example: **compare it with the current example** |
- **Unconfirmed:**
  - the StackSets execution role name `stacksets-exec-*` used in the SCP exemption. If it differs, the StackSet fails in every member account: check one member's IAM roles after the first deployment;
  - whether GuardDuty's `ALL` auto-enable already covers the management account (the explicit member may then report "already a member");
  - whether Inspector's enabler can activate the management account without a separate member association.
- **Existing services.** Already-enabled GuardDuty, Security Hub or Inspector administrators, Config recorders (for example from AWS Control Tower) or an existing organisation trail make the apply or the StackSet fail. Adopt or remove them first. Control Tower landing zones already manage much of this stack and conflict with it.
- **The RCP and the region SCP cut access by design.** Anything today reaching the organisation's data from outside, or running in another region, stops. Roll out through a test OU.
- **The organisation ruleset blocks merges** in every repository without CodeQL results or the central workflow. Apply it once the Code Security configuration and the central workflow are in place.

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check (incl. Checkov SARIF), four plans on pull requests, four applies on `main`, `terraform-ok` |
| [`.github/workflows/_root.yml`](./.github/workflows/_root.yml) | Plan one root; apply the saved plan behind `infra-<scope>`; writes the `log-archive` profile |
| [`.github/CODEOWNERS`](./.github/CODEOWNERS) | Who must review what |
| [`bootstrap/main.tf`](./bootstrap/main.tf) | The organisation, centralised root access, delegations, delegation policy |
| [`bootstrap/trail.tf`](./bootstrap/trail.tf) | The organisation trail |
| [`bootstrap/management.tf`](./bootstrap/management.tf) | The management account's Config recorder |
| [`bootstrap/roles.tf`](./bootstrap/roles.tf) | OIDC provider; every CI role in the security and log-archive accounts; the aggregator role |
| [`bootstrap/state.tf`](./bootstrap/state.tf) | State bucket (adopted), its key, per-scope prefixes |
| [`bootstrap/github.tf`](./bootstrap/github.tf) | This repository's environments, variables and ruleset |
| [`bootstrap/locals.tf`](./bootstrap/locals.tf) | Scopes, subjects, the names contract |
| [`log-archive/main.tf`](./log-archive/main.tf), [`log-archive/config.tf`](./log-archive/config.tf), [`log-archive/kms.tf`](./log-archive/kms.tf) | The audit archive, the Config history, the log key |
| [`security/guardduty.tf`](./security/guardduty.tf), [`security/securityhub.tf`](./security/securityhub.tf), [`security/inspector.tf`](./security/inspector.tf), [`security/analyzers.tf`](./security/analyzers.tf) | Organisation-wide detection |
| [`security/config.tf`](./security/config.tf), [`security/templates/config-recorder.yaml`](./security/templates/config-recorder.yaml) | The recorder StackSet and its template; the aggregator |
| [`security/alerting.tf`](./security/alerting.tf), [`security/kms.tf`](./security/kms.tf) | Alert rules, topic, its key |
| [`organization/main.tf`](./organization/main.tf) | SCPs, RCP, EC2 declarative policy, attachments |
| [`github/main.tf`](./github/main.tf) | Actions policy, workflow token defaults, organisation ruleset |
| `*/tests/*.tftest.hcl` | Unit tests |
| [`.tflint.hcl`](./.tflint.hcl), [`.github/dependabot.yml`](./.github/dependabot.yml) | Linting, dependency updates |
