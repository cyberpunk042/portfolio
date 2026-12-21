# Infrastructure-as-code catalogue: design

|                |                                                                                                                         |
| -------------- | ----------------------------------------------------------------------------------------------------------------------- |
| **Scope**      | Nine Terraform examples (DevOps, DevSecOps, MLOps × Startup, Scale-up, Enterprise) and their pages on the site          |
| **Builds on**  | The CI/CD pipeline catalogue in [`catalog/pipelines/`](../../catalog/pipelines) and the UX work of [`docs/ux/`](../ux) |
| **Date**       | 2026-12-17                                                                                                              |
| **Status**     | Accepted; implemented in the change that adds this document                                                            |

## 1. Goal

> "Its good and all but what I want even more than the current porfolio is to add the examples pipelines for DevOps, DevSecOps, MLOps, for various company size with a proper preview and readme section with explanation of everything. we will do it for CI/CD/Pipelines and later we will do it for IaC, e.g. Terraform."

The pipeline catalogue is done. This document designs the IaC half with the same bar: a working example per discipline and company size, a preview, and a README that explains every decision.

## 2. Principles

1. **Each stack is the infrastructure its sibling pipeline needs.** Every pipeline README ends with a "One-time setup" section: `gcloud` commands, IAM roles, GitHub environments and variables to create by hand. The matching IaC stack replaces that section. Its outputs are exactly the variables the pipeline reads, under the same names. The two catalogues tell one story: _this pipeline deploys to this infrastructure, and here is the code for both._
2. **Controls are justified by company size.** The same rule as [`catalog/tiers.yaml`](../../catalog/tiers.yaml): a control appears at the tier where the cost of the failure it prevents exceeds the cost of running it. A startup does not get a landing zone; an enterprise does not get a single state file.
3. **No long-lived credentials, and no secret in state.**
   - CI reaches clouds through OIDC federation only.
   - Database passwords are either managed by the cloud (`manage_master_user_password` on RDS) or passed through [write-only arguments](https://developer.hashicorp.com/terraform/language/manage-sensitive-data/write-only) (Terraform ≥ 1.11), so they never reach the state or the plan.
4. **Trust is bound to identifiers that cannot be recycled.** See [§6.3](#63-oidc-trust-bound-to-immutable-identifiers).
5. **Everything is validated offline, every time.** `terraform fmt`, `validate`, TFLint, Trivy, and `terraform test` with **mock providers**. The tests need no cloud account and no credentials, so they run in this repository's CI on every pull request.
6. **Honest status.** Like the pipelines, every stack is marked _statically validated_: it is formatted, validated against the real provider schemas, linted, scanned and unit-tested, but it has **not** been applied to a real cloud account by this repository. Each README says exactly what was checked and what was not.

## 3. The nine stacks

| Stack                 | Cloud        | What it provisions                                                                                                                                                                                                         | Replaces (pipeline README)                                                                           |
| --------------------- | ------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| DevOps · Startup      | Google Cloud | State bucket; Workload Identity pool bound to the repository ID; Artifact Registry with cleanup policies; Cloud Run service; deploy and runtime service accounts                                                            | [DevOps Startup §6](../../catalog/pipelines/devops/startup/README.md#6-one-time-setup)             |
| DevOps · Scale-up     | AWS          | VPC and EKS in Auto Mode per environment; the `app` namespace and namespace-scoped EKS access entries for the deploy roles; ECR; GitHub environments, reviewers, variables and ruleset. No database: the pipeline's chart has none                            | [DevOps Scale-up §6](../../catalog/pipelines/devops/scaleup/README.md#6-one-time-setup)            |
| DevOps · Enterprise   | AWS, multi-account | Shared-services, staging and production accounts, reached through hub roles; one ECR repository per service, pulled by the workload accounts; private EKS clusters with Argo CD as the managed EKS capability, reading the GitOps repository through CodeConnections; an in-VPC runner for the few in-cluster objects; rulesets with a merge queue; policy checks on every plan, ticketed production changes, nightly drift detection. CI never holds cluster credentials | [DevOps Enterprise §6](../../catalog/pipelines/devops/enterprise/README.md#6-one-time-setup)       |
| DevSecOps · Startup   | GitHub + AWS | Dependabot, the `main` ruleset (`security-gate` + `terraform-ok`) and the `infrastructure` environment as code, in an administrator-applied bootstrap; an AWS account baseline (multi-region CloudTrail, GuardDuty, IAM Access Analyzer, high-severity and root-use findings e-mailed, S3/snapshot/AMI public sharing blocked, EBS encryption and IMDSv2 by default, security contact, budget)   | [DevSecOps Startup §6](../../catalog/pipelines/devsecops/startup/README.md#6-one-time-setup)       |
| DevSecOps · Scale-up  | GitHub + AWS | A dedicated security repository (reviewed plan, security reviewer on every apply). Adds a CloudTrail archive under S3 Object Lock, AWS Config history, Security Hub with AWS FSBP and CIS 3.0, GuardDuty Runtime Monitoring, Inspector for ECR, EC2 and Lambda, unused-access analysis, High/Critical findings routed from Security Hub, and a `security` ruleset requiring `security-gate` and CodeQL results on `main`     | [DevSecOps Scale-up §6](../../catalog/pipelines/devsecops/scaleup/README.md#6-one-time-setup)      |
| DevSecOps · Enterprise | AWS Organizations + GitHub organisation | A security repository whose CI never holds management-account credentials. A delegated security account runs GuardDuty, Security Hub (central configuration), Inspector, Access Analyzer and a Config StackSet for every account; an organisation trail and Config history in a log-archive account under Object Lock COMPLIANCE; SCPs protecting the baseline and restricting regions, a data-perimeter RCP, an EC2 declarative policy; an organisation ruleset requiring the central workflow and CodeQL, actions pinned by SHA | [DevSecOps Enterprise](../../catalog/pipelines/devsecops/enterprise/README.md)                     |
| MLOps · Startup       | Google Cloud | The DevOps Startup foundation, sized for model serving, plus prediction logs routed to a partitioned BigQuery dataset from day one                                                                                          | [MLOps Startup §6](../../catalog/pipelines/mlops/startup/README.md#6-one-time-setup)               |
| MLOps · Scale-up      | Google Cloud | A project per environment plus a shared one; DVC remote that can grow but not be rewritten; MLflow on Cloud Run behind IAM, backed by connector-only Cloud SQL whose password is written once through write-only arguments; every identity and project role in bootstrap; reader, trainer, builder and per-environment deployers; staging and production serving with prediction logs | [MLOps Scale-up §6](../../catalog/pipelines/mlops/scaleup/README.md#6-one-time-setup)              |
| MLOps · Enterprise    | Google Cloud | Four projects, one per trust boundary (security, ml, training, serving); private regional GKE reached only through the IAM-checked DNS endpoint, GPU pools that scale from zero; the pipeline's runner groups as Actions Runner Controller scale sets with keys from Secret Manager; Argo CD limited to InferenceServices; CMEK on every store; HA, passwordless Cloud SQL for MLflow; policy as code, merge queue, ticketed production applies and nightly drift | [MLOps Enterprise §6](../../catalog/pipelines/mlops/enterprise/README.md#6-one-time-setup)         |

The cloud per stack is the one its sibling pipeline already deploys to. DevSecOps has no deploy target of its own, so its stacks secure the GitHub side and the AWS estate that the DevOps and DevSecOps Enterprise pipelines run on.

## 4. How the tiers differ

| Concern                      | Startup                                                                     | Scale-up                                                                                    | Enterprise                                                                                                                           |
| ---------------------------- | --------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| Root modules and state       | One stack plus a one-off `bootstrap`                                        | One root per environment plus `global`; local modules in `modules/`                         | Layered roots per account and environment (for example `registry`, `network`, `platform`), each with its own state                  |
| State backend                | GCS (native locking) or S3 with `use_lockfile` (DynamoDB locking is deprecated) | Same, one key per root                                                                      | Same, one bucket per account; data sources rather than remote state to join layers                                                   |
| Terraform's own CI identity  | `plan` (read-only, any branch) and `apply` (`main` only)                     | `plan`, and one `apply` identity per environment bound to the GitHub environment            | Hub role assumed through OIDC, then a role per target account                                                                        |
| Plan and apply               | Plan on the pull request; on `main`, plan and apply in one job               | Plan uploaded as an artefact; the **same plan file** is applied after the environment gate | Same, plus a merge queue, affected-roots detection, and production applies only through a change-controlled promotion               |
| Static analysis              | `fmt`, `validate`, TFLint, Trivy                                            | Same plus Checkov; SARIF in code scanning                                                   | Same, plus **policy as code** (Conftest / OPA on the plan JSON) with its own unit tests                                             |
| Tests                        | `terraform test` with mock providers                                        | Same, per module                                                                            | Same, plus policy tests (`conftest verify`)                                                                                         |
| GitHub configuration         | Outputs printed for `gh variable set`                                       | Environments, reviewers, variables and the `main` ruleset managed by Terraform              | Organisation-level rulesets                                                                                                          |
| Drift                        | none                                                                        | none (plans on every change surface it)                                                     | Nightly drift detection opens or updates an issue                                                                                    |

## 5. Toolchain

All versions were read from their primary sources on the date of this document. Workflow actions are pinned to full commit SHAs, which this repository's unit tests already enforce for every catalogue workflow.

| Tool                                                             | Version | Source and note                                                                                                                                                                       |
| ---------------------------------------------------------------- | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Terraform                                                        | 1.17.3  | `releases.hashicorp.com`. Uses 1.11 write-only arguments, 1.10 S3 lock files, 1.7 test mocks; 1.16 `lifecycle { destroy = false }` and `terraform graph -format=mermaid` are noted where relevant |
| `hashicorp/google`                                               | 8.12.0  | `releases.hashicorp.com`                                                                                                                                                              |
| `hashicorp/aws`                                                  | 6.75.0  | `releases.hashicorp.com`                                                                                                                                                              |
| `hashicorp/helm`                                                 | 3.3.0   | Argo CD bootstrap only                                                                                                                                                                |
| `integrations/github`                                            | 6.13.0  | GitHub releases of `integrations/terraform-provider-github`                                                                                                                          |
| `hashicorp/setup-terraform`                                      | v4.0.1  | Pinned by SHA                                                                                                                                                                         |
| TFLint, AWS and Google rulesets                                  | 0.66.0, 0.50.0, 0.41.0 | Checksum-verified in [`scripts/install-iac-tools.sh`](../../scripts/install-iac-tools.sh)                                                                          |
| Trivy                                                            | 0.77.0  | Misconfiguration scanning of HCL and of plan JSON                                                                                                                                     |
| Checkov                                                          | 3.4.15  | Second engine from Scale-up                                                                                                                                                           |
| Conftest / OPA                                                   | 0.71.1 / 1.23.3 | Policy as code at Enterprise                                                                                                                                                  |

## 6. Decisions

### 6.1 Terraform, with OpenTofu compatibility noted

The request names Terraform, and HashiCorp's own documentation is the reference the examples follow. OpenTofu is a credible alternative. Each README states which features block a switch: write-only arguments and the S3 `use_lockfile` setting exist in both, but the version constraints and lock files differ.

### 6.2 Conftest on the plan, not Terraform Policy, for the policy gate

Terraform 1.17 made Terraform Policy generally available. Its documentation, however, describes enforcement through HCP Terraform, and the `-policies` flag in the 1.17 CLI reference is documented only for `terraform query` runs in HCP Terraform. The local `tfpolicy` CLI only tests and validates policies. These examples run in plain GitHub Actions, so the enforceable, vendor-neutral choice is OPA through Conftest on `terraform show -json`. The Enterprise READMEs name Terraform Policy as the native option for teams on HCP Terraform.

### 6.3 OIDC trust bound to immutable identifiers

GitHub's OIDC reference states that repositories created after **15 July 2026**, or that opt in, use an _immutable_ subject (`repo:OWNER@OWNER-ID/REPO@REPO-ID:ref:refs/heads/BRANCH`), because name-only subjects can be recreated by someone else once a name is freed.

- **Google Cloud.** Workload Identity providers map `repository_id` and `repository_owner_id` and test those in the attribute condition. This holds for either `sub` format.
- **AWS.** IAM trust policies can only test `sub` and `aud` for GitHub. Each stack builds the expected subjects from the owner and repository names **and** IDs, and an `oidc_subject_format` input chooses `immutable` (the default, and the only format for new repositories) or `legacy`.

The existing pipeline READMEs show name-based conditions. The IaC stacks are the stricter reference, and say so.

### 6.4 Local modules, no registry modules

Each example keeps its modules in `./modules/<name>` (the layout HashiCorp's style guide recommends when no private registry is used).

- Every line that creates a resource is in the example, so it can be read and reviewed.
- Nothing is fetched at `init` except official providers.

The Enterprise READMEs explain how the same modules move to versioned repositories or a private registry.

### 6.5 Apply the plan that was reviewed

From Scale-up, the `apply` job downloads the plan file produced earlier in the same run and applies it, after the environment approval. If the state changed in between, Terraform rejects the stale plan rather than applying something nobody reviewed. Startup re-plans and applies in one job on `main`: one team, one environment, and the pull-request plan was already reviewed.

### 6.6 The bootstrap problem, stated rather than hidden

The bucket that holds the state, and the identities CI uses to run Terraform, cannot be created by that same CI. Each tier has a small `bootstrap/` root that an administrator applies once from a workstation. Its state is then migrated into the bucket it created. Everything else goes through CI.

### 6.7 Clusters in Terraform, workloads in GitOps

Terraform creates clusters, node pools and the identities workloads use. Workloads and cluster add-ons (KServe, Actions Runner Controller, Prometheus, Kyverno) are installed by Argo CD from Git, as the Enterprise pipelines already assume. The one exception is the Argo CD bootstrap itself, the usual "GitOps bridge". MLOps · Enterprise makes a second, deliberate exception for Actions Runner Controller (§6.9).

### 6.8 DevOps · Enterprise: managed Argo CD on private clusters

The Enterprise pipeline's promise is that **CI never holds cluster credentials**: it writes to a GitOps repository and clusters pull. The stack keeps that promise with a private API endpoint, which leaves one question: how does anything get into the cluster at all?

| Need | Choice | Why, and the alternative rejected |
|---|---|---|
| Argo CD itself | The **EKS capability for Argo CD** (`aws_eks_capability`, type `ARGOCD`) | AWS runs, patches and scales it outside the cluster, and it reaches private clusters by EKS ARN. A Helm-installed Argo CD would need Terraform to reach the private API on every upgrade, and its controller would be one more thing to patch |
| Argo CD sign-in | IAM Identity Center, which the capability requires | No local users; the Identity Center groups map to `ADMIN`, `EDITOR` and `VIEWER` |
| Argo CD reading the GitOps repository | **AWS CodeConnections** (`codeconnections:UseConnection` on the capability role) | No Git token or GitHub App key in a Kubernetes Secret, in Secrets Manager or in Terraform state. The connection is approved once in the console |
| Argo CD's rights in the cluster | Two access policies on the capability role's access entry: `AmazonEKSAdminViewPolicy` for the whole cluster (read only), and `AmazonEKSEditPolicy` scoped to exactly the `<service>-<env>` namespaces | This is the EKS guide's least-privilege setup: Argo CD reads everything to discover resources, check health and compute diffs, but writes only in the application namespaces. The guide's quick start grants cluster admin and warns against it in production. Terraform creates the namespaces from `services.yaml`, the same list as the ECR repositories, so Argo CD needs no cluster-scoped write |
| The few in-cluster objects (cluster registration, AppProject, ApplicationSet, namespaces) | A Terraform root run by a **CodeBuild-hosted GitHub Actions runner inside the environment's VPC** | The private endpoint is reachable only from the VPC. Opening it to GitHub-hosted runners would undo the design; self-hosted runners on EC2 or Kubernetes would be more infrastructure to patch |
| Accounts and Terraform identities | One account each for shared services, staging and production. GitHub's OIDC token reaches only **hub roles** in the shared-services account; each workload account trusts one hub role, not GitHub | Account isolation is real rather than tag-based. Adding an account means one trust policy, not a new OIDC provider |
| Production infrastructure changes | Applied only by a manually dispatched, ticketed workflow, behind a freeze calendar and an approval; staging applies on merge | The same change-control model as the pipeline's `promote.yml` |
| Policy | Conftest on every plan's JSON, with its own unit tests (`conftest verify`) | §6.2 |
| What the runner is trusted with | No identity of its own: its CodeBuild role can only write its logs, use the connection and manage its network interface. Jobs get AWS and cluster access only through the hub roles, as on GitHub's runners | A CodeBuild webhook cannot tell a pull-request job from a `main` job (`HEAD_REF` does not apply to `WORKFLOW_JOB_QUEUED`, and a pull request can rename its workflow), so the control has to be identity, not the runner. What a pull-request job does gain is a network position in the VPC. That residual risk is written down in the stack's README |

Sources: Amazon EKS User Guide, *EKS Capabilities* chapter ([`awsdocs/amazon-eks-user-guide`](https://github.com/awsdocs/amazon-eks-user-guide), `latest/ug/capabilities/argocd-*.adoc`, November 2026): considerations, repository access, cluster registration ("The default `kubernetes.default.svc` is not supported"), private access; *Access policies* (namespace wildcards and lists); Terraform AWS provider, `aws_eks_capability` and `aws_codebuild_webhook` (`WORKFLOW_JOB_QUEUED`); AWS CodeBuild, *Label overrides supported with the CodeBuild-hosted GitHub Actions runner*.

### 6.9 MLOps · Enterprise: GPU runners and GitOps serving on private GKE

The Enterprise pipeline needs two self-hosted runner groups: `ml-training`, which trains pull requests on GPUs, and `ml-deploy`, which reads InferenceServices. It also needs a serving cluster that only GitOps changes. The stack answers where each of those runs, with which identity, and how Terraform reaches it.

| Need | Choice | Why, and the alternative rejected |
|---|---|---|
| Separation | Four projects: `security` (keys, state, identities), `ml` (registry, data, MLflow), `training`, `serving` | Pull-request code runs on the training cluster. It must never share a project, network, node identity or key with serving or with the data. A project per environment, as in Scale-up, would put training and serving together |
| Reaching private clusters from Terraform | GKE's **DNS-based endpoint**, IP endpoints disabled, GitHub-hosted runners | GKE checks IAM before the request reaches Kubernetes, and the endpoint has a publicly trusted certificate. DevOps · Enterprise needed an in-VPC runner (§6.8) because EKS has no equivalent; here that runner, its network position and its patching disappear |
| Runner groups | **Actions Runner Controller scale sets installed by Terraform**, not by Argo CD (deviation from §6.7) | The training cluster runs untrusted code and has no GitOps agent; adding one would place a Git credential where pull requests run. The scale set's name, group and labels are the contract with `ml/github`'s runner groups. Its credentials span Google IAM (a Workload Identity grant on the secrets) and Kubernetes (the SecretSync), so they belong in one reviewed change |
| Runner App keys | Secret Manager (CMEK, regional) → GKE **secret sync** → the Secret ARC reads; added by an administrator with `gcloud` | The key never appears in a variable, plan or state. Google recommends mounting files where software can read them; ARC reads only a Kubernetes Secret, so synchronisation is the supported path |
| Plans that refresh Helm releases | Release records in a namespace of their own; `tf-plan` has `container.viewer` plus `get`/`list` on Secrets there only | `container.viewer` has no Secrets permission. Helm stores releases as Secrets, so without this a plan either fails or needs a role that reads every credential in the cluster |
| `ml-training` workflow restriction | Repository-restricted, **not** workflow-restricted | Selected workflows match a pinned ref, and pull-request runs use `refs/pull/<n>/merge`, so a restriction to `ml-ci.yml@refs/heads/main` would refuse every pull request. The pipeline README said otherwise and was corrected. Isolation comes from ephemeral, restricted runners with no cloud identity and from `ml-trainer` accepting `main` only |
| Argo CD | Installed by Helm, with no admin account, no SSO and no exposed server; projects, ApplicationSet and Application delivered by the `argocd-apps` chart | `argocd --core` goes through the Kubernetes API, hence IAM. `kubernetes_manifest` cannot plan Argo CD's custom resources before their CRDs exist |
| MLflow's database | Cloud SQL with IAM database authentication through an Auth Proxy **sidecar**, trusted client certificates and connectors required | Cloud Run's built-in Cloud SQL integration takes no flags, and `--auto-iam-authn` needs one. No password exists, unlike Scale-up's write-only one |
| Change control | Training applied on merge; `ml` and `serving` only through `production.yml` (ticket, freeze, approval); a merge queue on `main` | As DevOps · Enterprise (§6.8). The ticket and run ID also reach Cloud Audit Logs through the provider's user-agent extension, recorded as `callerSuppliedUserAgent`, which Google marks as unauthenticated |

Sources: Google Cloud documentation, November–December 2026: GKE *Network isolation* (DNS-based endpoint), *Use the Secret Manager add-on*, *Sync secrets to Kubernetes Secrets*, *Workload Identity Federation for GKE*, *Running GPUs*; Cloud SQL *Cloud SQL Auth Proxy* and *IAM database authentication*; Cloud Logging *AuditLog*. GitHub documentation, *Managing access to self-hosted runners* and *Managing a merge queue*. Actions Runner Controller 0.15.1 charts and controller source (`scaleSetLabels`, `controllerServiceAccount`). Argo CD 3.6.6, *Declarative setup*. Terraform Google provider, *Provider reference* (`GOOGLE_TERRAFORM_USERAGENT_EXTENSION`).

## 7. Validation in this repository

[`scripts/lint-iac.sh`](../../scripts/lint-iac.sh) runs on every root and module of every stack:

| Check                                   | Catches                                                                 |
| --------------------------------------- | ----------------------------------------------------------------------- |
| `terraform fmt -check -recursive`       | Formatting drift                                                        |
| `terraform init -backend=false` + `validate` | Wrong arguments and types, against the real provider schemas      |
| TFLint with the AWS and Google rulesets | Invalid instance types and regions, deprecated syntax, unused declarations, naming |
| Trivy `config`                          | Misconfigurations (public buckets, unencrypted storage, open ingress…); every accepted finding is an inline, justified exception. Scanned with the same `TF_VAR_*` as the example's own workflow, from `scripts/lint-iac-vars/<discipline>/<tier>.env`: some checks only fire once a variable resolves a name. The script fails if a file and its workflow name different variables |
| `terraform test`                        | Behaviour: names, IAM scoping, trust conditions, protection flags, outputs, against mock providers |
| `conftest verify`                       | The Enterprise policies themselves                                     |

The IaC workflows inside each example are linted like every other catalogue workflow (actionlint, ShellCheck, zizmor).

**Not validated:** no stack is applied to a real account. Quotas, organisation policies, regional availability (for example of a GPU type) and IAM propagation delays only show up on a real apply. Each README lists what to watch for on the first one.

## 8. Site

| Element      | Behaviour                                                                                                                                                                                                   |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Routes       | `/infrastructure`, `/infrastructure/:discipline`, `/infrastructure/:discipline/:tier`, in English and French; the same components as the pipelines (card, switcher, pager, README and file sections). Only published stacks are prerendered: `INFRA_STACKS` in `app/catalog/ids.ts` lists them, and the build fails if it and `catalog/infrastructure/` disagree |
| Navigation   | A header item "Infrastructure"; breadcrumbs `Home › Infrastructure › DevOps › Startup`; the same 3 × 3 switcher in the rail, with unpublished stacks drawn as inert dashed cells. The index lists a discipline without stacks as planned, not as an empty grid |
| Preview      | The stack's own CI workflows drawn as job graphs, like a pipeline, plus a **resource inventory**: every root (the directories declaring a state backend, checked against `roots` in `catalog.yaml`), the resource blocks it declares by type, and each module it calls, expanded recursively. Read from the `.tf` files at build time by a small HCL lexer (`app/catalog/terraform.ts`) that understands strings, interpolation, comments and heredocs and fails the build on anything it cannot follow; the one maintained Node HCL parser ships with CDKTF, which HashiCorp has deprecated. Counts are blocks, not instances |
| Cross-links  | Each pipeline page links to "the infrastructure it deploys to" when that stack is published; each stack links back to the pipeline named in its `catalog.yaml`, which the build checks exists. The home page has an Infrastructure section next to the pipeline catalogue |
| README       | Same section structure as the pipeline READMEs: who it is for, at a glance, resource walkthrough, security model, repository contract, one-time setup, operating it, decisions, next tier, validation, files |

## Sources

- HashiCorp, [Terraform style guide](https://developer.hashicorp.com/terraform/language/style) (file layout, `./modules/`, one directory per environment without HCP Terraform, version pinning). Read from the documentation source, [`hashicorp/web-unified-docs`](https://github.com/hashicorp/web-unified-docs), `content/terraform/v1.17.x`.
- HashiCorp, [S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3) ("DynamoDB-based locking is deprecated"; `use_lockfile`), [GCS backend](https://developer.hashicorp.com/terraform/language/backend/gcs), [Tests: mocks](https://developer.hashicorp.com/terraform/language/tests/mocking), [Write-only arguments](https://developer.hashicorp.com/terraform/language/manage-sensitive-data/write-only).
- HashiCorp, [Terraform policy](https://developer.hashicorp.com/terraform/policy) and [Compare policy frameworks](https://developer.hashicorp.com/terraform/policy/compare) (`content/terraform-policy/v0.5.x`); `terraform query` CLI reference for `-policies`.
- HashiCorp, Terraform [1.15](https://github.com/hashicorp/terraform/blob/v1.15/CHANGELOG.md), [1.16](https://github.com/hashicorp/terraform/blob/v1.16/CHANGELOG.md) and [1.17](https://github.com/hashicorp/terraform/blob/v1.17/CHANGELOG.md) changelogs.
- GitHub, [OpenID Connect reference: immutable subject claims](https://docs.github.com/en/actions/reference/security/oidc#immutable-subject-claims) (read from [`github/docs`](https://github.com/github/docs), `content/actions/reference/security/oidc.md`).
- Google Cloud, [Workload Identity Federation with deployment pipelines](https://cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines).
- Provider schemas: `terraform providers schema -json` for the exact provider versions above.
