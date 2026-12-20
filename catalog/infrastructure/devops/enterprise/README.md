# DevOps · Enterprise — separate accounts, private clusters, GitOps and change control, as code

**What this is.** The Terraform code for the platform behind the [DevOps · Enterprise pipeline](../../../pipelines/devops/enterprise/README.md). It creates:

- three AWS accounts: shared services, staging and production;
- a private Kubernetes cluster in each environment, with Argo CD deploying from the GitOps repository;
- one image registry per service;
- the GitHub rules the pipeline depends on: the merge queue, the environments, and who may push to the GitOps repository.

Production infrastructure changes follow the same change control as production releases: ticket, freeze calendar, approval.

**The problem it solves.** At this size, a mistake in staging must not be able to touch production, and "be careful" is not a control. People forget rules in review; consoles get changed by hand and nobody notices; and an infrastructure pipeline with cluster credentials is exactly what an attacker would target. Auditors also expect production infrastructure changes to carry a ticket and an approver, just like application releases.

**How it works**, in five steps:

1. **Separate accounts, chained roles.** GitHub signs in to one *hub* role in the shared-services account, which can only switch to the matching Terraform role in one target account. Staging's apply role cannot even reach the production account.
2. **Every plan is checked against written rules.** Besides the code scanners, Conftest reads each plan and refuses, for example, a public cluster endpoint, a role without its permissions boundary, an open firewall rule, or deleting a cluster or key. A plan that breaks a rule cannot be applied.
3. **Staging applies on merge.** Pull requests plan only the parts the change affects, read-only. On `main`, those parts are applied in order; the parts that talk to Kubernetes run on a runner inside the private network, because the cluster endpoints are not reachable from the internet.
4. **Production applies under change control.** `production.yml` is started by hand with a change ticket. It checks the freeze calendar, waits for a change approver who is not the author, checks the calendar again, and records the ticket in the AWS session name, so CloudTrail shows it.
5. **Drift is reported every night.** Every part is planned read-only; one GitHub issue lists what differs from the code and is closed when a night is clean.

**What you need:**

- an AWS organisation with three accounts, and IAM Identity Center for people;
- an administrator with access to the management account, for the bootstrap;
- two GitHub Apps for Terraform, plus the pipeline's own GitOps App;
- an AWS connection to GitHub for Argo CD, and the setup in §6.

**What you get:**

- staging and production fully isolated, and CI with no path into the clusters;
- written rules enforced on every plan;
- production infrastructure changed only with a ticket and an approval;
- drift noticed the next morning.

The infrastructure behind the [DevOps · Enterprise pipeline](../../../pipelines/devops/enterprise/README.md): everything its "One-time setup" section asked for, written as Terraform, plus what an enterprise platform adds around it.
- **AWS:**
  - three accounts (shared services, staging, production), reached through hub roles;
  - one ECR repository per service;
  - in each environment, a private EKS Auto Mode cluster with Argo CD as an **EKS managed capability**, and a CodeBuild-hosted GitHub Actions runner inside the VPC.
- **GitHub:** the application repository's variables, environments and `main` ruleset with a **merge queue**; the GitOps repository's ruleset, where only the pipeline's App may push.
- **Kubernetes:** the namespaces Argo CD deploys to, the cluster registration, an AppProject and the ApplicationSet that turns `apps/<service>/overlays/<env>` into Applications.

The promise of the pipeline, **CI never holds cluster credentials**, holds here too. The API endpoints are private, and Argo CD reaches its cluster through AWS. The one Terraform root that talks to Kubernetes runs on a runner inside the VPC.

> **Status: statically validated.** It has been formatted and validated against the real `hashicorp/aws` 6.75, `integrations/github` 6.13 and `hashicorp/kubernetes` 3.6 schemas. It has been linted with TFLint, scanned with Trivy and Checkov, and unit-tested with `terraform test` against mock providers: 75 tests across 7 roots and 7 modules. Its 6 plan policies have 14 tests of their own ([§10](#10-validation-and-known-limitations)). It has not been applied to real accounts from this repository.


### How to read this page

| If you want to… | Read |
|---|---|
| Decide whether this fits your organisation | §1, then §9 |
| See what gets created, and who applies it | §2 |
| Understand each resource and why it is configured that way | §3 |
| Know which rules every plan must pass | §3.6 |
| See which workflow applies what, and when | §3.7 |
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
| AWS (Amazon Web Services) organisation, account, IAM (Identity and Access Management) Identity Center | An organisation groups several AWS accounts; an account is a hard boundary for resources and permissions. Identity Center is how people sign in to them. |
| IAM role, ARN (Amazon Resource Name; plural ARNs), STS (Security Token Service) | A role is an identity with fixed permissions that a trusted party assumes for a short time; STS issues those one-hour sessions. An ARN is the unique name of an AWS resource. |
| Hub role, role chaining | A role in the shared-services account that GitHub signs in to first, and whose only power is to assume one Terraform role in one target account. |
| Permissions boundary | A policy that grants nothing but caps what a role can ever do; `platform-boundary` is attached to every role Terraform creates. |
| Conftest, policy | Conftest checks a file against rules written in the Rego language. Here it reads each Terraform plan as JSON (§3.6). |
| Drift | A difference between what the code says and what exists, usually from a manual change. |
| Amazon EKS (Elastic Kubernetes Service), Auto Mode, private endpoint | AWS's managed Kubernetes; in Auto Mode AWS also runs the machines. A private endpoint means the cluster's control API is reachable only from inside its network. |
| CodeBuild-hosted runner | A GitHub Actions runner that AWS CodeBuild starts inside the private network for one job, so Terraform can reach the private cluster. |
| GitOps, Argo CD, EKS managed capability | The deployment is described in a Git repository and Argo CD applies it to the cluster. AWS runs Argo CD for you as a capability of EKS. |
| AppProject, ApplicationSet, CRD (CustomResourceDefinition; plural CRDs) | Argo CD objects: an AppProject limits what may be deployed where; an ApplicationSet creates one application per service folder. A CRD is how a tool adds such object types to Kubernetes. |
| CodeConnections | An AWS service holding the link to GitHub, so Argo CD can read the GitOps repository without a stored Git credential. |
| Merge queue | A GitHub feature that tests approved pull requests combined with `main` before merging them. |
| GitHub environment, ruleset | An environment (`infra-staging`, `infra-production`, …) has its own rules, such as reviewers; a ruleset is the set of rules on a branch. |
| GitHub App | An app installed on chosen repositories with chosen permissions; its tokens last one hour. Here `infra-reader` reads GitHub settings for plans, `infra-writer` changes them for applies, and the pipeline's `gitops-writer` is the only one that may push to the GitOps repository. |
| Change ticket, freeze calendar, ITSM (IT service management) | A ticket (`CHG` + 7 digits) records that a change was requested; the freeze calendar lists periods with no production changes. ITSM tools such as ServiceNow hold the tickets. |
| Amazon ECR (Elastic Container Registry) | AWS's image registry; one repository per service. |
| VPC (Virtual Private Cloud; plural VPCs), NAT (network address translation) gateway | A private network per environment; a NAT gateway lets private machines reach out without being reachable. |
| KMS (Key Management Service), SSE (server-side encryption) | KMS holds encryption keys; SSE-KMS encrypts stored data with one. One key per account and environment. |
| S3 (Simple Storage Service), ACLs (access control lists), TLS (Transport Layer Security) | S3 holds the state; ACLs are disabled; the bucket refuses connections without TLS encryption. |
| CloudTrail | AWS's record of every API call, with the session name that here carries the change ticket. |
| RBAC (role-based access control), namespace | Kubernetes' own permission system, and a partition of the cluster. Argo CD may edit only `<service>-<env>` namespaces. |
| MLOps (machine-learning operations) | Mentioned in §9 for model-serving object types a later tier would add. |
| CIDR (Classless Inter-Domain Routing) range | A block of network addresses, such as `10.20.0.0/16`. |
| CODEOWNERS (the code owners file) | A GitHub file naming who must approve changes to each path. |
| OCI (Open Container Initiative) | The standard format for container images; ECR stores the build provenance as OCI attachments (referrers) next to each image. |
| Kubernetes objects: HPA (HorizontalPodAutoscaler), PDB (PodDisruptionBudget), Ingress | The kinds of objects Argo CD may create for an application: automatic scaling, a minimum of running copies during maintenance, and an entry point for web traffic. |
| CSI (Container Storage Interface) driver | A plugin that mounts secrets from a secrets manager as files, so they never sit in Kubernetes Secrets. |
| SLOs (service level objectives) | Targets such as availability or response time, mentioned for automated canary analysis (§9). |

## 1. Who this is for

| Aspect | Detail |
|---|---|
| Team | 100+ engineers, many services in one monorepo, a platform team, a change-approval process with tickets and freezes |
| Cloud | An AWS organisation: one account for shared services, one per environment, IAM Identity Center for people |
| Repositories | The application monorepo (pipeline `ci.yml`, `release.yml`, `promote.yml`), the GitOps repository Argo CD reads, and this one for the infrastructure |
| Wants | An incident or a mistake in staging cannot reach production, because they share no account. Rules enforced on every plan rather than remembered in review. Production infrastructure changed only with a ticket, outside freezes, after approval. Drift noticed the next morning |
| Already has, or adds next | Organisation-wide guardrails (SCPs, GuardDuty, an organisation trail): [DevSecOps · Enterprise](../../devsecops/enterprise/README.md) |

## 2. Infrastructure at a glance

```mermaid
flowchart LR
  subgraph GH["GitHub"]
    infra["infrastructure repo<br/>terraform.yml · production.yml · drift.yml"]
    app["application monorepo<br/>merge queue · release · promote"]
    gitops["GitOps repo<br/>apps/&lt;svc&gt;/overlays/&lt;env&gt;"]
  end
  subgraph Shared["shared-services account"]
    oidc["GitHub OIDC provider"]
    hub["hub-plan · hub-apply-&lt;scope&gt;"]
    ecr["ECR, one repo per service"]
    build["build (app main)"]
  end
  subgraph Stg["staging account"]
    tfs["terraform-plan / -apply"]
    eks1["private EKS Auto Mode"]
    argo1["Argo CD capability"]
    run1["CodeBuild runner in VPC"]
  end
  subgraph Prd["production account"]
    tfp["terraform-plan / -apply"]
    eks2["private EKS Auto Mode"]
    argo2["Argo CD capability"]
    run2["CodeBuild runner in VPC"]
  end
  infra --> oidc --> hub
  app --> oidc --> build -- push --> ecr
  hub -- chain --> tfs & tfp
  run1 -- "API 443" --> eks1
  run2 -- "API 443" --> eks2
  argo1 -- "CodeConnections" --> gitops
  argo2 -- "CodeConnections" --> gitops
  argo1 -- "Edit in &lt;svc&gt;-staging" --> eks1
  argo2 -- "Edit in &lt;svc&gt;-production" --> eks2
  eks1 & eks2 -- pull --> ecr
```

| Root | Account | Applied by | Resources |
|---|---|---|---|
| `bootstrap` | all three | An administrator, from the organisation's management account | State bucket settings and key per account (buckets adopted); `platform-boundary` per account; `terraform-plan` and `terraform-apply` per account; GitHub OIDC provider and hub roles (shared); GitHub connection (staging, production); this repository's environments, variables and ruleset |
| `shared/registry` | shared | `terraform.yml`, `infra-shared` | ECR repository per service, pull policy for the workload accounts, `build` role |
| `shared/github` | shared (state only) | `terraform.yml`, `infra-shared` | Application repository variables, `staging`/`production` environments, `main` ruleset with merge queue; GitOps repository ruleset |
| `envs/staging/platform` | staging | `terraform.yml`, `infra-staging` | KMS key, VPC, private EKS cluster, Argo CD capability and its access, private Argo CD endpoint, runner |
| `envs/staging/gitops` | staging | `terraform.yml`, `infra-staging`, **on the staging runner** | Namespaces, cluster registration, AppProject, ApplicationSet |
| `envs/production/platform` | production | `production.yml`, `infra-production` | As staging, sized for production |
| `envs/production/gitops` | production | `production.yml`, `infra-production`, **on the production runner** | As staging |

The environment roots are thin: each `main.tf` lists only what differs (CIDR, NAT layout, deletion protection, quotas) and calls [`modules/environment`](./modules/environment/main.tf) or [`modules/gitops`](./modules/gitops/main.tf). [`services.yaml`](./services.yaml) is the one list of services; the registry, both platforms and both gitops roots read it.

## 3. Resource walkthrough

### 3.1 `bootstrap`: accounts, hub roles and the gates

**Three accounts, one baseline each** ([`modules/account-baseline`](./modules/account-baseline/main.tf)). Bootstrap calls the module once per account, through the role AWS Organizations created there (`OrganizationAccountAccessRole` by default). Each provider is pinned with `allowed_account_ids`, so a wrong role ARN fails instead of applying one account's baseline to another.

- **State bucket and key.** One bucket per account, created by hand and adopted by an `import` block. It has versioning (90 days, at least 50 versions), blocked public access, ACLs disabled and TLS only. It is encrypted with SSE-KMS and a customer-managed key, **without** an S3 Bucket Key, so every state read is a `kms:Decrypt` event in CloudTrail. Production's state is not even in the same account as staging's.
- **Platform boundary** ([`boundary.tf`](./modules/account-baseline/boundary.tf)). The ceiling for every role Terraform creates (`/platform/`) and for the Terraform roles themselves (`/terraform/`).

| Deny | Effect |
|---|---|
| `iam:CreateRole` / `PutRolePermissionsBoundary` without this boundary | No role escapes the ceiling |
| `iam:DeleteRolePermissionsBoundary` | No role drops it |
| Every IAM write verb outside `role/platform/*`, `role/aws-service-role/*` and `instance-profile/eks*` | The Terraform and hub roles, the OIDC provider, this policy and human access are out of reach. No IAM user or access key can be created |
| State bucket and key settings (policy, versioning, encryption, deletion) | The state cannot be weakened from CI |
| Deleting or re-pointing the GitHub connection | The connection an administrator approved stays the one in use |

**Hub and spoke** ([`hub.tf`](./bootstrap/hub.tf)). GitHub's OIDC token is accepted in **one** account. A workflow job gets a hub role there and chains into the target account's Terraform role, which trusts that hub role and nothing else.

| Role | Account | Trusted by | Can do |
|---|---|---|---|
| `hub-plan` | shared | `…:pull_request`, `…:ref:refs/heads/main` of this repository | `sts:AssumeRole` + `sts:TagSession` on the three `terraform-plan` roles, nothing else |
| `hub-apply-<scope>` | shared | `…:environment:infra-<scope>` | The same, on **its own account's** `terraform-apply` only |
| `terraform-plan` | each | `hub-plan` | `ReadOnlyAccess`; read the account's states; write only `*.tflock` |
| `terraform-apply` | each | `hub-apply-<scope>` | `PowerUserAccess`; IAM on `/platform/` roles; pass them to the listed services; the account's states |

So "who can change production" is a single trust policy in a single account: a job of the `infra-production` environment of this repository, which GitHub only issues after that environment's gates (branch `main`, a change approver other than the author). `sts:TagSession` is allowed because `configure-aws-credentials` tags the chained session with the repository, workflow, actor and commit, so CloudTrail records them with every call. Subjects use GitHub's immutable format (`repo:OWNER@ID/REPO@ID:…`), so a recreated repository gets no access; older repositories set `subject_format = "legacy"`.

**GitHub connections** ([`connection.tf`](./modules/account-baseline/connection.tf)). In each workload account there is one CodeConnections connection, `github`. The runner checks out code and registers through it, and Argo CD reads the GitOps repository through it. It is created `PENDING`; an administrator completes the handshake (§6.3). The platform roots look it up by name and refuse to plan until it is `AVAILABLE`.

**This repository's gates** ([`github.tf`](./bootstrap/github.tf)).
- Environments `infra-shared`, `infra-staging` and `infra-production`: branch `main` only, `can_admins_bypass = false`. `infra-production` requires the change approvers and prevents self-review.
- Repository variables, among them `TF_TARGETS`: per scope, the account, the state bucket and the two role ARNs a job chains into.
- The `main` ruleset: one approval **from a code owner** (`.github/CODEOWNERS`), stale approvals dismissed, last-push approval, conversations resolved, and `terraform-ok` with the branch up to date.

### 3.2 `shared/registry`

- **One ECR repository per service**, named after it, because `release.yml` pushes `${ECR_REGISTRY}/<service>`.
  - Tags are immutable and every push is scanned.
  - Images expire by count (200 by default, validated ≥ 30), never by age. Attestations (untagged OCI referrers) are left alone.
  - A precondition refuses a service name that is not a DNS label, since it also names the namespace `<service>-<env>`.
- **Pull policy**: the staging and production accounts may `BatchGetImage`, `GetDownloadUrlForLayer` and `BatchCheckLayerAvailability`. Their IAM decides which principal pulls: the EKS Auto Mode node role (`AmazonEC2ContainerRegistryPullOnly`). Nothing else is granted.
- **`build` role**: trusted for `ref:refs/heads/main` of the monorepo (what `release.yml`'s `build` job presents). It can push to the services' repositories and call `ecr:GetAuthorizationToken`. No delete.

### 3.3 `shared/github`

The pipeline's repository-level contract ([pipeline README §6](../../../pipelines/devops/enterprise/README.md#6-one-time-setup)):

| Setting | Value |
|---|---|
| Variables | `AWS_REGION`, `AWS_BUILD_ROLE_ARN`, `ECR_REGISTRY` (shared-services registry), `GITOPS_REPOSITORY` (name only), `GITOPS_APP_CLIENT_ID` |
| Environments | `staging` and `production`, branch `main` only, no admin bypass. `production` requires the change approvers and prevents self-review |
| Monorepo `main` ruleset | One code-owner approval, last-push approval, conversations resolved. **Merge queue** (squash, groups of up to 5, all-green), required check `ci-gate` |
| GitOps `main` ruleset | Pull requests with a code-owner approval for people. The pipeline's App is the **only bypass actor**, so `release.yml` and `promote.yml` push and nobody else does |

The App's private key (`GITOPS_APP_PRIVATE_KEY`) is the pipeline's one secret. It is set by hand on the two environments, never through Terraform, so never in state. A test fails if the variables stop matching what the pipeline reads.

### 3.4 `envs/<env>/platform`

**KMS key.** One per environment, rotated yearly. It encrypts Kubernetes Secrets and every log group (control plane, flow logs, Argo CD, runner); its policy lets CloudWatch Logs use it for this account's log groups only.

**Network** ([`modules/network`](./modules/network/main.tf)). Three zones chosen by **zone ID**, private `/20`s for nodes and pods, public `/24`s for load balancers and NAT. Staging (`10.10.0.0/16`) has one NAT gateway; production (`10.20.0.0/16`) has one per zone. The default security group has no rules. Flow logs are kept a year.

**Private EKS Auto Mode** ([`modules/eks`](./modules/eks/main.tf)).
- `endpoint_public_access = false`: the API exists only inside the VPC.
- Auto Mode runs nodes, storage and load balancing.
- Kubernetes 1.36 on standard support. Secrets are envelope-encrypted, all five control-plane log types are on and kept a year, and the API authenticates through access entries only, with no implicit admin for the creator.
- Production has deletion protection.

| Access entry | Access policy | Scope |
|---|---|---|
| `terraform-apply` | `AmazonEKSClusterAdminPolicy` | Cluster |
| Break-glass roles (`terraform.tfvars`) | `AmazonEKSClusterAdminPolicy` | Cluster |
| `terraform-plan` | `AmazonEKSViewPolicy` (no Secrets) | Cluster |
| `terraform-plan` | `AmazonEKSAdminViewPolicy` (with Secrets) | Namespace `argocd` only: the cluster registration Secret holds an ARN, no credential |
| Argo CD capability role | `AmazonEKSAdminViewPolicy` | Cluster (read: discovery, health, diff) |
| Argo CD capability role | `AmazonEKSEditPolicy` | Namespaces `<service>-<env>` only |

There is no deploy identity at all: CI never deploys.

**Argo CD as an EKS capability** ([`argocd.tf`](./modules/environment/argocd.tf)).
- AWS runs, patches and scales it outside the cluster, and reaches the private API itself.
- People sign in through **IAM Identity Center**. The groups in `terraform.tfvars` map to `ADMIN` and `VIEWER`; at least one `ADMIN` is required.
- Git is read through the account's **CodeConnections** connection (`codeconnections:UseConnection`, the capability role's only AWS permission). No Git token, App key or Argo CD admin password exists anywhere.
- `delete_propagation_policy = RETAIN`: removing Argo CD leaves the applications running.
- The UI and API are served through an `eks-capabilities` **VPC endpoint** (HTTPS from the VPC only). Operators need a network path into the VPC; `argocd_private_endpoint = false` keeps the public endpoint behind Identity Center.
- The controllers' logs (application, applicationset, commit server, repo server, server) are delivered to one encrypted log group, kept a year.

**In-VPC runner** ([`runner.tf`](./modules/environment/runner.tf)). A CodeBuild project acts as a GitHub Actions runner for **this repository only**. A job asks for it with `runs-on: codebuild-platform-<env>-runner-${{ github.run_id }}-${{ github.run_attempt }}`; CodeBuild receives `WORKFLOW_JOB_QUEUED` through its webhook and starts a fresh container for that one job.
- It runs in the private subnets. Its security group allows **no inbound** traffic and outbound HTTPS only. The cluster security group admits it on 443 only.
- Its service role can write its logs, use the connection and manage its network interface in the private subnets. **It is not an identity**: jobs get AWS and cluster access only through the hub roles, exactly as on GitHub's runners.
- Not privileged (no Docker daemon). The project is encrypted with the environment key, its logs are kept a year, and builds time out after 60 minutes.

### 3.5 `envs/<env>/gitops`

A separate root, because a Kubernetes provider configured from a cluster cannot plan before that cluster exists. It runs on the environment's runner and authenticates with `aws eks get-token` as the plan or apply role.

[`modules/gitops`](./modules/gitops/main.tf) creates:
- **Namespaces** `<service>-<env>` ([`modules/app-namespace`](./modules/app-namespace/main.tf)): Pod Security `restricted`, a ResourceQuota and a LimitRange. Argo CD can edit inside them, not create, relabel or delete them.
- **Cluster registration**: Secret `in-cluster` in `argocd`, `server` = the cluster **ARN**, bound to the environment's project. The capability does not register its own cluster and does not support `kubernetes.default.svc`.
- **AppProject** `<env>`:
  - source: the GitOps repository through CodeConnections, nothing else;
  - destinations: `in-cluster` and the services' namespaces only;
  - no cluster-scoped kinds, and only application kinds in namespaces (Deployment, Service, ConfigMap, ServiceAccount, HPA, PDB, Ingress), so no RBAC, quotas or Secrets;
  - orphaned resources are reported.
- **ApplicationSet** `apps-<env>`: one Application per `apps/*/overlays/<env>`, `prune` and `selfHeal`, with no `CreateNamespace`. An overlay for a service missing from `services.yaml` has no namespace and no permission, so it fails to sync instead of creating one.

The pipeline's [`gitops-repo/argocd/applicationset.yaml`](../../../pipelines/devops/enterprise/gitops-repo/argocd/applicationset.yaml) is the production ApplicationSet this root applies.

### 3.6 `policy/`: rules on every plan

Trivy and Checkov read the code; [Conftest](./policy/terraform.rego) reads the **plan** (`terraform show -json`), with variables, modules and defaults resolved: what AWS would receive. A plan that breaks a rule is not uploaded, so it cannot be applied.

| Rule | Denies |
|---|---|
| Private clusters | `aws_eks_cluster` with `endpoint_public_access = true` |
| Bounded roles | `aws_iam_role` without a permissions boundary |
| Immutable images | `aws_ecr_repository` that is not `IMMUTABLE` |
| No internet ingress | Security group rules or groups open to `0.0.0.0/0` or `::/0` |
| Tagged resources | AWS resources missing `managed-by`, `stack`, `root` or `environment` (provider `default_tags`) |
| Protected resources | Deleting or replacing a cluster, a KMS key, an S3 bucket or the Argo CD capability. Doing it on purpose means changing this rule in a reviewed pull request first |

[`terraform_test.rego`](./policy/terraform_test.rego) has a passing and a failing case for each rule (`conftest verify`, run by the `check` job).

### 3.7 Workflows

| Workflow | When | What |
|---|---|---|
| [`terraform.yml`](./.github/workflows/terraform.yml) | Pull requests | `check` (fmt, validate, tests, TFLint, Trivy, Checkov to code scanning, policy tests, shellcheck); `changes` ([`affected-roots.sh`](./scripts/affected-roots.sh)); plan of each affected root, production included, read-only and policy-checked; `terraform-ok` |
| | Push to `main` | Affected roots in order: `shared-registry` → `shared-github` → `staging-platform` → `staging-gitops`, each plan applied behind its `infra-<scope>` environment |
| [`production.yml`](./.github/workflows/production.yml) | Manual, from `main` | Ticket (`CHG` + 7 digits) and change window; then `production-platform` and `production-gitops`. Each plan waits for a change approver, the freeze calendar is checked **again** after approval, and the ticket goes into the AWS session name. `emergency: true` skips the freeze checks, not the approval |
| [`drift.yml`](./.github/workflows/drift.yml) | Nightly | Plans every root read-only. One `drift` issue lists the roots whose plan is not empty; it is updated while drift lasts and closed when a night is clean |
| [`_root.yml`](./.github/workflows/_root.yml) | Called by the others | Plan one root (hub → account role, Conftest, artefact); apply that plan behind the environment |

A root is affected when its directory, a module it uses (directly or through another module), or `services.yaml` (for roots that read it) changed. Changes to the workflows, `policy/` or `scripts/` affect every root, because they change how plans run.

## 4. Security model

| Threat | Control |
|---|---|
| A leaked long-lived key | None exists. Every AWS credential is a one-hour STS session from an OIDC token, every GitHub credential a one-hour App installation token, and Git access from AWS goes through CodeConnections |
| CI as a path into clusters | API endpoints are private; CI has no deploy role. Argo CD pulls from Git. The only Kubernetes writes from CI are the gitops roots' few objects, by `terraform-apply`, behind `infra-<env>` |
| A pull request changing infrastructure | Pull requests reach `hub-plan` only, which can assume only plan roles, and the read-only GitHub App. Writing keys are environment secrets a pull-request job cannot resolve |
| Staging reaching production | Separate accounts, state buckets, keys, clusters and Terraform roles. `hub-apply-staging` can assume only the staging account's apply role |
| CI widening its own permissions | The boundary in every account; hub and Terraform roles under `/terraform/`, out of its reach; bootstrap applied by an administrator only |
| A production change without change control | `infra-production` (change approver, not the author, `main` only), applied only from `production.yml`: ticket, freeze calendar before and after approval. CloudTrail records the ticket in the session name |
| A rule forgotten in review | Conftest on every plan; protected types cannot be deleted by a routine apply |
| Argo CD deploying beyond its remit | Edit in `<service>-<env>` only; the AppProject limits source, destinations and kinds; namespaces, quotas and Pod Security are the platform's |
| A manual change in the console | Nightly drift detection; `selfHeal` reverts in-cluster drift within minutes |
| Losing or corrupting a state | Versioned, KMS-encrypted, per account; deletion prevented by Terraform and the boundary |

**Residual risks, stated.**
- **Pull-request jobs on the in-VPC runner.** CodeBuild's webhook cannot tell a pull-request job from a `main` job: `HEAD_REF` does not apply to `WORKFLOW_JOB_QUEUED`, and a pull request can rename its workflow. Any job of this repository can therefore ask for the runner, including the production one. It gets no identity from it (pull requests still reach read-only roles only), but it does get a network position inside the VPC. The API also requires IAM, and the cluster security group admits the runner on 443 only. Keep this repository private, disable forking, require approval for workflows from outside collaborators, and keep anything else out of these VPCs.
- **Reads.** `AmazonEKSAdminViewPolicy` lets Argo CD read Secrets cluster-wide: this is the EKS guide's least-privilege setup, because Argo CD diffs what it manages. `terraform-plan` reads Secrets in `argocd` only. Keep application credentials out of Kubernetes Secrets (use a secrets manager and the CSI driver), and these reads stay harmless.
- `PowerUserAccess` is broad inside each account. The boundary and account isolation, not this policy, limit an apply role.
- `iam:PassedToService` for EKS capabilities is not documented. The apply role may pass **exactly** `platform-<env>-argocd` without a service condition, rather than any `/platform/` role.
- The GitHub App tokens cannot be narrowed in the workflow (§8); the Apps' installation permissions are the control.
- Ticket validation is format-only, as in the pipeline. Add an ITSM lookup in `production.yml`'s `validate` job to check that the ticket exists and is approved.

## 5. Repository contract

```text
.                                    # the infrastructure repository
├── .github/
│   ├── workflows/terraform.yml      # check · affected plans · shared → staging applies · terraform-ok
│   ├── workflows/production.yml     # ticketed, freeze-aware production change
│   ├── workflows/drift.yml          # nightly plans → one drift issue
│   ├── workflows/_root.yml          # plan + policy one root; apply that plan
│   ├── CODEOWNERS                   # who approves what (the ruleset requires it)
│   └── dependabot.yml               # providers and actions, weekly, 7-day cooldown
├── bootstrap/                       # applied by an administrator
├── shared/{registry,github}/
├── envs/{staging,production}/{platform,gitops}/
├── modules/                         # account-baseline, github-oidc-role, network, eks,
│                                    # environment, gitops, app-namespace
├── policy/                          # Conftest rules and their tests
├── scripts/                         # affected-roots.sh, check-change-window.sh
├── services.yaml                    # the services: ECR, namespaces, Argo CD scope
├── change-freezes.tsv               # production freeze calendar (UTC)
└── tests/mocks/aws.tfmock.hcl
```

| Item | Expectation |
|---|---|
| `.terraform.lock.hcl` in every root | Committed; CI runs `init -lockfile=readonly`. Hashes for Linux, macOS and Windows on amd64 and arm64 |
| `terraform.tfvars` | Committed where a root has non-secret settings of its own: Identity Center ARN and group IDs, break-glass roles, App IDs. Nothing else matching `*.tfvars` is (`.gitignore`) |
| Names | A contract: roots rebuild ARNs from account IDs and fixed names (`terraform-{plan,apply}`, `hub-*`, `platform-boundary`, `platform-<env>`, `platform-<env>-argocd`, `build`, connection `github`). Tests fail if they change |
| Service names | DNS labels; they name ECR repositories and namespaces |

**Variables of this repository** (set by bootstrap): `AWS_REGION`, `ACCOUNTS`, `TF_TARGETS`, `HUB_PLAN_ROLE_ARN`, `OIDC_SUBJECT_FORMAT`, `APP_REPOSITORY`, `GITOPS_REPOSITORY`, `INFRA_REPOSITORY`, `CHANGE_APPROVERS` (JSON where structured). Per `infra-<scope>` environment: `HUB_APPLY_ROLE_ARN`. Set by hand: `GH_PLAN_APP_CLIENT_ID`, `GH_APPLY_APP_CLIENT_ID`.

**Secrets** (set by hand, never in Terraform): `GH_PLAN_APP_KEY` at repository level; `GH_APPLY_APP_KEY` on `infra-shared`.

## 6. One-time setup

### Values to replace

The values committed in this example are not yours. Each one ends with an `# EXAMPLE` comment, and `.github/CODEOWNERS` names the placeholder organisation `@ORG`. Replace the value, then delete the comment. Until every one is gone, the apply job stops at its first step, **No example values left**, before it asks for any credential, and prints the lines that remain.

| File | Values | Where to find yours |
|---|---|---|
| `.github/CODEOWNERS` | `@ORG` and the team names | Your organisation's login, and its team slugs: `gh api orgs/<org>/teams --jq '.[].slug'` |
| `shared/github/terraform.tfvars` | `gitops_app`: `client_id`, `app_id` | The GitOps App of §6.4: `gh api apps/<app-slug> --jq '{client_id: .client_id, app_id: .id}'` |
| `envs/staging/platform/terraform.tfvars`, `envs/production/platform/terraform.tfvars` | `identity_center` (`instance_arn`, `region`); the two group IDs in `argocd_rbac`; in production, `break_glass_role_arns` | §6.5: `aws sso-admin list-instances`, then `aws identitystore list-groups --identity-store-id <id> --filters AttributePath=DisplayName,AttributeValue=<group>`. The incident role's ARN is in IAM, in the production account, under `aws-reserved/sso.amazonaws.com/` |


### 6.1 Accounts and state buckets

Create (or choose) three member accounts of your AWS organisation, and enable IAM Identity Center. In each account, create the state bucket:

```bash
REGION=ca-central-1
for ACCOUNT in SHARED_ID STAGING_ID PRODUCTION_ID; do
  BUCKET="acme-tfstate-${ACCOUNT}"
  # run with credentials for $ACCOUNT (e.g. an Identity Center admin profile)
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
    --create-bucket-configuration LocationConstraint="$REGION"
  aws s3api put-public-access-block --bucket "$BUCKET" \
    --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
done
```

### 6.2 Bootstrap (an administrator, from the management account)

```bash
cd bootstrap
cat > bootstrap.s3.tfbackend <<'EOF'
bucket      = "acme-tfstate-SHARED_ID"
region      = "ca-central-1"
assume_role = { role_arn = "arn:aws:iam::SHARED_ID:role/OrganizationAccountAccessRole" }
EOF
export GITHUB_TOKEN="$(gh auth token)"   # an administrator of the infrastructure repository
terraform init -backend-config=bootstrap.s3.tfbackend
terraform apply \
  -var='accounts={"shared":"SHARED_ID","staging":"STAGING_ID","production":"PRODUCTION_ID"}' \
  -var='state_buckets={"shared":"acme-tfstate-SHARED_ID","staging":"acme-tfstate-STAGING_ID","production":"acme-tfstate-PRODUCTION_ID"}' \
  -var="infra_repository=$(gh api repos/OWNER/INFRA --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')" \
  -var="app_repository=$(gh api repos/OWNER/MONOREPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')" \
  -var="gitops_repository=$(gh api repos/OWNER/GITOPS --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')" \
  -var='change_approvers={"teams": [TEAM_ID]}'
```

The first apply imports the three buckets and sets up each account's baseline. It then creates the OIDC provider and hub roles in shared services, the GitHub connections in staging and production, and this repository's environments, variables and ruleset. Team IDs: `gh api orgs/OWNER/teams/TEAM --jq .id`.

### 6.3 GitHub connections (once per workload account)

In the staging and in the production account, open **Developer Tools → Settings → Connections**, choose `github` (*Pending*) and **Update pending connection**. Install the *AWS Connector for GitHub* app on your organisation, or reuse its installation, giving it the **infrastructure** and **GitOps** repositories only. The status becomes *Available*. Until then, the platform roots stop at a postcondition that says so.

### 6.4 GitHub Apps

| App | Permissions | Installed on | Credentials |
|---|---|---|---|
| `infra-reader` | Administration, Environments, Variables: **read**; Metadata: read | Monorepo and GitOps repository | Client ID → variable `GH_PLAN_APP_CLIENT_ID`; key → repository secret `GH_PLAN_APP_KEY` |
| `infra-writer` | Administration, Environments, Variables: **read and write**; Metadata: read | Monorepo and GitOps repository | Client ID → variable `GH_APPLY_APP_CLIENT_ID`; key → `infra-shared` environment secret `GH_APPLY_APP_KEY` |
| `gitops-writer` (the pipeline's) | Contents: read and write | GitOps repository only | Client ID and App ID → [`shared/github/terraform.tfvars`](./shared/github/terraform.tfvars); key → `GITOPS_APP_PRIVATE_KEY` on the monorepo's `staging` and `production` environments |

### 6.5 Identity Center and per-environment settings

Fill [`envs/<env>/platform/terraform.tfvars`](./envs/production/platform/terraform.tfvars) with:
- the Identity Center instance ARN (`aws sso-admin list-instances`);
- the group IDs for Argo CD's `ADMIN` and `VIEWER` (`aws identitystore list-groups`);
- the break-glass role ARNs.

These values are identifiers, not secrets, and are reviewed like code.

### 6.6 First apply

1. **Actions → terraform → Run workflow** on `main`. It applies `shared-registry`, `shared-github`, `staging-platform` (about 20 minutes: cluster, capability, runner) and `staging-gitops`, which runs on the new runner.
2. **Actions → production → Run workflow** with a change ticket. Approve the platform plan, then the gitops plan.

After step 1 the pipeline's `release.yml` can build, push and pin staging digests, and Argo CD deploys them. After step 2, `promote.yml` works.

## 7. Operating it

| Task | How |
|---|---|
| Change infrastructure | Pull request → read the affected plans → a code owner approves → merge. Shared and staging apply on `main`. Then run `production.yml` with a ticket; a change approver reads the production plans |
| Add a service | One line in `services.yaml`, then a pull request. It creates the ECR repository, both namespaces and Argo CD's permission, and the AppProject's destinations. Then the monorepo's `services/<name>/` and the GitOps overlays |
| Upgrade Kubernetes | `kubernetes_version` in `envs/staging/platform/main.tf`, merge, watch staging; then production in a second pull request and change |
| Give an Identity Center group Argo CD access | Edit `argocd_rbac` in the environment's `terraform.tfvars`; application-level access comes from project roles |
| Drift issue opened | Read which roots. A console change: revert it or codify it. A pending production change: run `production.yml` |
| Emergency during a freeze | `production.yml` with `emergency: true` and an emergency ticket; approval still applies |
| Delete something protected | Remove its type from `protected_types` in `policy/terraform.rego` in a reviewed pull request, apply, restore the rule |
| Change a hub or Terraform role, or the boundary | A pull request to `bootstrap/` or `modules/account-baseline/` (code owners include security), applied by an administrator |
| Upgrade a provider | Dependabot's pull request, or `terraform init -upgrade` and `terraform providers lock -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64` in every root |

## 8. Design decisions and trade-offs

| Decision | Why | Cost |
|---|---|---|
| One account per environment, plus shared services | Isolation that does not depend on tags or on each service supporting `aws:ResourceTag` | Three accounts to bootstrap; cross-account ECR pulls |
| Hub roles instead of an OIDC provider per account | One place lists what GitHub may reach; workload accounts trust an AWS principal, not an external issuer | Two hops per job, and a one-hour chained session |
| Argo CD as an EKS capability, not Helm | AWS runs and upgrades it; it reaches private clusters without network plumbing; sign-in is Identity Center | Requires Identity Center. Less customisable than a self-run Argo CD (no `argocd admin`, project tokens instead of login) |
| CodeConnections for Git | No credential in the cluster or in state | A console handshake per account |
| Private API plus an in-VPC CodeBuild runner | The endpoint is unreachable from the internet; no runner fleet to patch | The residual risk in §4; the first apply of `gitops` waits for the platform |
| `services.yaml` read by five roots | One list for ECR, namespaces and Argo CD's scope; adding a service is one line | A change to it plans five roots |
| Conftest on the plan | Rules on resolved values; unit-tested; runs where plans run | Rules to maintain; bootstrap is not policy-checked (an administrator applies it) |
| Production applied from a separate, manual workflow | The change process (ticket, freeze, approver) is the same as the pipeline's `promote.yml` | Production lags staging until someone runs it; drift detection shows the gap every night |
| No merge queue on **this** repository | OIDC trust uses exact subjects; merge-queue refs (`gh-readonly-queue/main/pr-…`) are dynamic and would need a wildcard. Plans are required up to date with `main` instead, and applies are serialised | Merges wait for a rebase when `main` moved. The **monorepo** has its merge queue (§3.3) |
| AWS-managed key for ECR | Pull and push are decided by IAM and the repository policy; images hold no secrets | No key-level audit of pulls (recorded inline for Trivy) |
| One-year retention for every log group | Audit and change evidence | Cost grows with five control-plane and five Argo CD log streams |

## 9. Beyond this tier

- **Organisation guardrails**: SCPs (regions, root user, leaving the organisation), an organisation trail, GuardDuty and Security Hub from a delegated account: [DevSecOps · Enterprise](../../devsecops/enterprise/README.md).
- **An ITSM integration**: verify the change ticket's state through the ITSM API, and record the apply back on the ticket.
- **Progressive delivery**: Argo Rollouts and automated analysis (canary on SLOs) for the applications.
- **More kinds for applications**: the AppProject allows application kinds only. MLOps workloads (for example KServe `InferenceService`) or operators need their kinds and CRDs added deliberately, by the platform team.
- **A hub Argo CD**: one capability on a management cluster deploying to every environment, at the cost of a cluster that can write everywhere.

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (7 roots, 7 modules; aws 6.75.0, github 6.13.0, kubernetes 3.6.0; Terraform 1.17.3) | Valid |
| TFLint 0.66 (`terraform` preset `all`, AWS ruleset 0.50) | No issues |
| Trivy 0.77 `config` | No findings. Four accepted inline with reasons: AWS-0057 (boundary `Allow *`), AWS-0089 (no S3 access logs), AWS-0033 (ECR AWS-managed key), AWS-0104 (runner egress to HTTPS) |
| Checkov 3.4.15 | 317 passed, 0 failed, 41 skipped inline with reasons. The boundary's `Allow *` accounts for 27 (9 checks × 3 accounts), the state bucket's logging and replication for 9. Two are Checkov limitations: CKV_AWS_393 does not parse GitHub's immutable subjects, and CKV_AWS_339's version list ends at 1.35 |
| `terraform test` | 75 passed. Modules: account-baseline 8, github-oidc-role 7, network 7, eks 12, environment 9, gitops 6, app-namespace 2. Roots: bootstrap 8, registry 5, github 5, each platform 2, each gitops 1 |
| `conftest verify` (Conftest 0.71.1) | 14 passed |
| Argo CD manifests | The AppProject and ApplicationSet that Terraform builds were rendered with `terraform console` and pass `kubeconform -strict` (v0.8.0) against the community CRD catalogue's schemas. So does the pipeline's ApplicationSet |
| actionlint, shellcheck, zizmor | Clean; `github-app` accepted inline twice (§8) |
| `affected-roots.sh` | Exercised on a scratch repository. Changes to `modules/eks` and `modules/network` select both platform roots, through `modules/environment`. `modules/app-namespace` selects both gitops roots, `services.yaml` the five roots that read it, a `terraform.tfvars` its root, and `policy/` every root. `bootstrap/` and `README.md` select none |

The tests cover:
- the hub's GitHub trust;
- each hub apply role reaching only its own account;
- the plan hub reaching only plan roles;
- every workload role trusting only its hub role;
- the boundary keeping `/terraform/` out of reach;
- `PassRole` conditions;
- the pipeline contract (variables, merge queue, `ci-gate`, the GitOps bypass actor);
- the bootstrap names other roots rely on;
- Argo CD's access policies, sign-in, private endpoint and retention;
- the runner role's exact statements;
- a pending connection stopping the plan;
- the CodeConnections repository URL;
- registration by ARN, the AppProject's fences and the ApplicationSet's destination.

Six deliberate regressions were run, and each failed a test:
1. the apply role trusting the plan hub;
2. `hub-apply` reaching every account;
3. Argo CD's Edit policy at cluster scope;
4. the ApplicationSet back on `kubernetes.default.svc`;
5. `ecr:PutImage` granted to the workload accounts;
6. the public-endpoint rule disabled (caught by `conftest verify`).

While this stack was written, its checks caught one defect of mine. The copied `.gitignore` ignored every `*.tfvars`, so the committed settings would have been silently dropped; the rule is now explicit. Two decisions changed after reading AWS's source documentation:
- Argo CD gets the guide's read-plus-namespaced-write setup, not cluster admin;
- the capability role's trust has no `aws:SourceAccount` condition, because the guide documents none and an unverified condition could lock the capability out.

**Not validated, and what to watch for on a first apply:**
- Nothing here has run against real accounts. Mock providers do not evaluate IAM. Simulate the hub chain and the boundary (`aws iam simulate-principal-policy`) before relying on them.
- The policies were tested on synthetic plan documents. The first real plan is the first time they read provider-generated JSON.
- Cross-account pulls of KMS-encrypted (AWS-managed key) images were not exercised. If nodes fail to pull, check the ECR and KMS documentation for cross-account pulls in your region.
- The EKS capabilities API is new (2026). If `aws_eks_capability` or its log delivery types change, the provider's changelog is the reference.
- The runner's first job registers through the connection. If no runner picks the job up, check the webhook in the CodeBuild console and the connection's repository access.
- `terraform.tfvars` and `CODEOWNERS` hold example IDs and an `ORG` placeholder. §6, "Values to replace", lists them; the apply job refuses to run until they are replaced.

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check, affected plans on pull requests, shared and staging applies on `main`, `terraform-ok` |
| [`.github/workflows/production.yml`](./.github/workflows/production.yml) | Ticketed, freeze-aware, approved production change |
| [`.github/workflows/drift.yml`](./.github/workflows/drift.yml) | Nightly drift detection into one issue |
| [`.github/workflows/_root.yml`](./.github/workflows/_root.yml) | Plan one root through the hub, check it, apply it behind its environment |
| [`.github/CODEOWNERS`](./.github/CODEOWNERS) | Required reviewers by path |
| [`bootstrap/main.tf`](./bootstrap/main.tf), [`bootstrap/hub.tf`](./bootstrap/hub.tf), [`bootstrap/github.tf`](./bootstrap/github.tf) | Account baselines, hub roles, this repository's gates |
| [`modules/account-baseline`](./modules/account-baseline/main.tf) | State settings and key, boundary, Terraform roles, GitHub connection of one account |
| [`shared/registry`](./shared/registry/ecr.tf) | ECR per service, pull policy, build role |
| [`shared/github`](./shared/github/rulesets.tf) | Monorepo variables, environments, merge-queue ruleset; GitOps ruleset |
| [`modules/environment`](./modules/environment/main.tf) | One environment: key, network, cluster, [Argo CD](./modules/environment/argocd.tf), [runner](./modules/environment/runner.tf) |
| [`modules/network`](./modules/network/main.tf), [`modules/eks`](./modules/eks/main.tf) | VPC; private EKS Auto Mode and access entries |
| [`modules/gitops`](./modules/gitops/main.tf), [`modules/app-namespace`](./modules/app-namespace/main.tf) | Namespaces, cluster registration, AppProject, ApplicationSet |
| [`modules/github-oidc-role`](./modules/github-oidc-role/main.tf) | A role trusted for exact GitHub subjects |
| [`envs/*/platform/main.tf`](./envs/production/platform/main.tf), [`envs/*/gitops/main.tf`](./envs/production/gitops/main.tf) | What differs between environments |
| [`policy/terraform.rego`](./policy/terraform.rego), [`policy/terraform_test.rego`](./policy/terraform_test.rego) | Plan policies and their tests |
| [`scripts/affected-roots.sh`](./scripts/affected-roots.sh), [`scripts/check-change-window.sh`](./scripts/check-change-window.sh) | Changed paths → roots; freeze calendar, fails closed |
| [`services.yaml`](./services.yaml), [`change-freezes.tsv`](./change-freezes.tsv) | The services; the production freeze calendar |
| [`tests/mocks/aws.tfmock.hcl`](./tests/mocks/aws.tfmock.hcl) | Shared mock values |
