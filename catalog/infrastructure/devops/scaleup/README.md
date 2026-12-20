# DevOps · Scale-up — two EKS environments and their gates, as code

**What this is.** The Terraform code that creates the AWS and GitHub side of the [DevOps · Scale-up pipeline](../../../pipelines/devops/scaleup/README.md). It lives in its own repository, with its own reviewers, and creates:

- a Kubernetes cluster for staging and another for production, each in its own network;
- the image registry, and the roles the pipeline signs in as;
- the GitHub environments, approvals and branch rules that decide who may deploy.

**The problem it solves.** Two environments built by hand slowly become different, and then staging no longer proves anything about production. Approvals configured by clicking in GitHub can be removed by clicking. And the usual shortcut, giving the infrastructure pipeline administrator rights, means a mistake or a compromised workflow in staging can reach production, or grant itself more power.

**How it works**, in four steps:

1. **An administrator runs the bootstrap once.** It sets up the state storage and the trust between GitHub and AWS. It also creates Terraform's own roles: one that can only read, and one per scope (`global`, `staging`, `production`) that can change only its own resources. A permissions boundary caps every role Terraform creates, so no role can be made more powerful than the platform allows.
2. **Pull requests show plans.** Every part of the stack is planned read-only, in parallel, and the plans appear in the job summaries for review.
3. **`main` applies in order.** After merge, the shared resources are applied first, then staging, then production. Each part is planned and that exact saved plan is applied. Production waits for a reviewer other than the author.
4. **Staging and production come from one module.** Both environments call the same code and list only what differs (network ranges, number of NAT gateways, deletion protection, reviewers, quotas), so they cannot drift apart by accident.

**What you need:** an AWS account, an administrator to run the bootstrap, two GitHub Apps for Terraform's GitHub access (§6), and the application repository that runs the pipeline. **What you get:** two matching environments created from reviewed code, CI roles that cannot escape their scope or raise their own permissions, and a reviewer's approval in front of every production change, to code and to infrastructure alike.

The infrastructure behind the [DevOps · Scale-up pipeline](../../../pipelines/devops/scaleup/README.md): everything its "One-time setup" section asked you to click or script by hand, written as Terraform.
- **AWS:** the GitHub OIDC trust, the build and deploy roles, ECR, and a VPC and EKS cluster per environment.
- **GitHub:** the `app` namespace the deploy role is scoped to, the application repository's environments, reviewers, variables, and its `main` ruleset.

It lives in its **own repository**, next to the application repository, with its own reviewers.

> **Status: statically validated.** It has been formatted, validated against the real `hashicorp/aws` 6.75, `integrations/github` 6.13 and `hashicorp/kubernetes` 3.6 schemas, linted with TFLint and scanned with Trivy and Checkov. It is unit-tested with `terraform test` against mock providers: 47 tests across 6 roots and 5 modules ([§10](#10-validation-and-known-limitations)). It has not been applied to a real account from this repository.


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
| AWS (Amazon Web Services); CLI (command-line interface) | Amazon's cloud, and its command-line tool, used once to create the state bucket. |
| IAM (Identity and Access Management) role, ARN (Amazon Resource Name; plural ARNs) | A role is an AWS identity with a fixed set of permissions that a trusted party can assume for a short time. An ARN is the unique name of any AWS resource, such as a role. |
| Permissions boundary | An IAM policy that grants nothing but caps what a role can ever do. Here `platform-boundary` is attached to every role Terraform creates, and to Terraform's own roles. |
| STS (Security Token Service), `sub` (subject) | STS hands out the temporary credentials. The `sub` is the part of GitHub's OIDC token that says which repository, branch or environment the run is for; each role trusts exact subjects only. |
| GitHub environment | A named target (`infra-production`, `production`, …) with its own rules: allowed branch, required reviewers, *prevent self-review*. GitHub only issues a token for that environment to a job that passed its rules. |
| Ruleset | A set of GitHub rules on `main`: approvals, required checks, no force push. |
| Amazon EKS (Elastic Kubernetes Service), Auto Mode | AWS's managed Kubernetes. In Auto Mode, AWS also runs the machines, storage, load balancing and core add-ons. |
| Access entry, RBAC (role-based access control) | An access entry maps an IAM role to permissions inside the cluster. Kubernetes RBAC is the cluster's own permission system; the deploy role cannot change it. |
| Namespace, Pod Security Admission, ResourceQuota, LimitRange | A namespace is a partition of the cluster (`app`). Pod Security `restricted` refuses insecure pods; a ResourceQuota caps what the namespace may use; a LimitRange gives pods default sizes. |
| Amazon ECR (Elastic Container Registry) | AWS's image registry, with immutable tags and a scan on every push. |
| VPC (Virtual Private Cloud), subnet, NAT (network address translation) gateway, AZ (Availability Zone) | A VPC is a private network; subnets divide it per zone. A NAT gateway lets private machines reach the internet without being reachable. An AZ is one data-centre location of a region. |
| KMS (Key Management Service), SSE (server-side encryption) | KMS holds encryption keys. SSE-KMS means storage encrypts data with a KMS key; here state files, Kubernetes Secrets and logs. |
| S3 (Simple Storage Service), ACLs (access control lists), TLS (Transport Layer Security) | S3 stores the state files. ACLs are an older per-object permission system, disabled here. TLS is the encryption on the connection; the bucket refuses anything without it. |
| CloudTrail, flow logs | CloudTrail records every AWS API call. Flow logs record network connections accepted and refused in the VPC. |
| GitHub App | An app installed on chosen repositories with chosen permissions. Here, `infra-reader` lets plans read GitHub settings, `infra-writer` lets applies change them. |
| Amazon RDS (Relational Database Service) | AWS's managed database service, mentioned for when the application needs one (§8). |
| CIDR (Classless Inter-Domain Routing) range | A block of network addresses, such as `10.20.0.0/16`. |
| OCI (Open Container Initiative) | The standard format for container images; ECR stores the build provenance as OCI attachments (referrers) next to each image. |
| SARIF (Static Analysis Results Interchange Format) | The file format scanners use to send findings to GitHub code scanning; Checkov's results go there. |

## 1. Who this is for

| Aspect | Detail |
|---|---|
| Team | 15–100 engineers, several teams merging to the same services, one or two people who own the platform |
| Cloud | One AWS account for the product, staging and production side by side |
| Repositories | The application (pipeline `ci.yml`, `release.yml`, `_deploy.yml`), and this one for its infrastructure |
| Wants | Staging that is a real copy of production. A human approval before production changes, for code **and** for infrastructure. The plan that was reviewed is the plan that runs. GitHub settings declared, not clicked |
| Does not need yet | One AWS account per environment, policy as code, a merge queue, drift detection. These arrive at [Enterprise](../enterprise/README.md) |

## 2. Infrastructure at a glance

```mermaid
flowchart LR
  subgraph Infra["Infrastructure repository"]
    tfwf["terraform.yml"]
  end
  subgraph App["Application repository"]
    rel["release.yml<br/>build (main)"]
    dep["_deploy.yml<br/>staging · production"]
  end
  subgraph AWS["AWS account"]
    oidc["GitHub OIDC provider"]
    plan["terraform-plan<br/>PRs + main, read-only"]
    apply["terraform-apply-&lt;scope&gt;<br/>environment:infra-&lt;scope&gt;"]
    build["build<br/>ref:refs/heads/main"]
    deploy["deploy-&lt;env&gt;<br/>environment:&lt;env&gt;"]
    ecr["ECR app<br/>immutable, scan on push"]
    subgraph Stg["staging"]
      eks1["EKS Auto Mode<br/>namespace app"]
    end
    subgraph Prd["production"]
      eks2["EKS Auto Mode<br/>namespace app"]
    end
    s3["State bucket<br/>SSE-KMS, versioned"]
  end
  tfwf --> oidc
  rel --> oidc
  dep --> oidc
  oidc --> plan & apply & build & deploy
  build -- push --> ecr
  deploy -- "Edit, namespace app" --> eks1 & eks2
  plan -. read .-> s3
  apply -- "own prefix" --> s3
```

| Root | Applied by | Resources |
|---|---|---|
| `bootstrap` | An administrator, once (and for every change to it) | State bucket (adopted) and its KMS key; GitHub OIDC provider; `platform-boundary`; `terraform-plan`, `terraform-apply-{global,staging,production}`; this repository's environments, variables and ruleset |
| `global` | `terraform.yml`, environment `infra-global` | ECR repository, `build` role, application repository variables and `main` ruleset |
| `envs/<env>/platform` | `terraform.yml`, environment `infra-<env>` | KMS key, VPC (3 zones, flow logs), EKS cluster in Auto Mode, access entries, `deploy-<env>` role, GitHub environment `<env>` and its variables |
| `envs/<env>/cluster` | `terraform.yml`, environment `infra-<env>` | Namespace `app` with Pod Security `restricted`, ResourceQuota, LimitRange |

`envs/staging/*` and `envs/production/*` are thin: each `main.tf` lists only what differs (CIDR, NAT layout, deletion protection, reviewers, URL, quota) and calls [`modules/environment`](./modules/environment/main.tf). Staging and production cannot drift apart by accident; a difference is a line someone wrote.

## 3. Resource walkthrough

### 3.1 `bootstrap`: what Terraform needs before it can run

**State bucket and key** ([`state.tf`](./bootstrap/state.tf)).
- Created once with the AWS CLI, then adopted by an `import` block. Versioning keeps 90 days and at least 50 previous versions of every state file, public access is blocked, ACLs are disabled (`BucketOwnerEnforced`), and a bucket policy refuses anything but TLS.
- Encryption is SSE-KMS with a customer-managed key, **without** an S3 Bucket Key. Every read of a state file is then its own `kms:Decrypt` call, which CloudTrail records as a management event at no cost. That is why there are no S3 server access logs, a decision recorded inline for Trivy and Checkov.
- One prefix per scope: `bootstrap/`, `global/`, `staging/…`, `production/…`. The bucket policy denies each apply role every object outside its own prefix. `PowerUserAccess` would otherwise let staging read production's state.

**OIDC provider** ([`oidc.tf`](./bootstrap/oidc.tf)). Audience `sts.amazonaws.com` only. No thumbprint is pinned: AWS validates GitHub's certificate against its own trusted roots.

**The platform boundary** ([`boundary.tf`](./bootstrap/boundary.tf)). This is the central idea of the stack. Every role Terraform creates (path `/platform/`) and the Terraform roles themselves (path `/terraform/`) carry this permissions boundary. A boundary grants nothing; it caps what identity policies can grant. Its denies:

| Deny | Effect |
|---|---|
| `iam:CreateRole` / `PutRolePermissionsBoundary` without this boundary | No role can be created that escapes the ceiling |
| `iam:DeleteRolePermissionsBoundary` | No role can drop it |
| Every IAM write verb outside `role/platform/*` (and the paths AWS services own) | The Terraform roles, the OIDC provider, this policy and human access are out of reach. No IAM user or access key can be created |
| Bucket and key settings of the state (policy, versioning, encryption, deletion) | The state cannot be weakened or destroyed from CI |

So an apply role can build the roles a cluster needs (the cluster role, the node role, the flow-log role, `build`, `deploy-<env>`). It cannot create a role more powerful than itself or rewrite its own trust. Two AWS-owned paths are exempt, with the managed policy that needs each one cited in the code:
- `role/aws-service-role/*`: service-linked roles;
- `instance-profile/eks*`: EKS Auto Mode adds its node role to these.

**Terraform's identities** ([`main.tf`](./bootstrap/main.tf)).

| Role | Trusted `sub` (exact, no wildcard) | Permissions |
|---|---|---|
| `terraform-plan` | `…:pull_request`, `…:ref:refs/heads/main` of this repository | `ReadOnlyAccess`; read every state; write only `*.tflock` (so plans take the lock) |
| `terraform-apply-global` | `…:environment:infra-global` | `PowerUserAccess`; IAM on `/platform/` roles only; its own state prefix |
| `terraform-apply-staging` | `…:environment:infra-staging` | Same, plus: deny every action on resources tagged `environment = global` or `production`, and deny creating resources with those tags |
| `terraform-apply-production` | `…:environment:infra-production` | Same, symmetric |

The environment subject is the gate. GitHub only puts `environment:infra-production` in a token for a job that passed that environment's protection rules: branch `main`, and a reviewer other than the author.

**Subjects use GitHub's immutable format** (`repo:OWNER@OWNER_ID/REPO@REPO_ID:…`). Repositories created after 2026-07-15, and those that opted in, issue it. A recreated repository with the same name gets new IDs and no access. Older repositories set `subject_format = "legacy"`. A policy written for the wrong format rejects every token, so the format is an explicit input.

**This repository's own gates** ([`github.tf`](./bootstrap/github.tf)).
- Three environments, `infra-global`, `infra-staging` and `infra-production`, each deploying from `main` only, with `can_admins_bypass = false`. `infra-production` has required reviewers and *prevent self-review*.
- The repository variables the workflow reads.
- The `main` ruleset: one approval, stale approvals dismissed, the last pusher cannot approve, and the `terraform-ok` check from GitHub Actions.

These live in bootstrap because they decide who gets an apply role. The roles they protect must not be able to change them.

### 3.2 `global`: shared by both environments

**ECR `app`** ([`ecr.tf`](./global/ecr.tf)).
- Immutable tags (the pipeline tags by commit SHA and deploys by digest) and scan on push.
- The lifecycle policy expires **by count** (100 images by default, validated ≥ 30), never by age. Production can run an image built weeks ago, and its rollback target must still exist.
- Untagged objects are left alone: here they are the build-provenance attestations attached to images (OCI referrers).

**`build` role** ([`main.tf`](./global/main.tf)).
- Trusted for `ref:refs/heads/main` of the application repository, which is what the `build` job of `release.yml` presents.
- Push to this one repository, plus `ecr:GetAuthorizationToken` (which has no resource-level permissions). No delete: images leave by the lifecycle policy only.

**Application repository settings** ([`github.tf`](./global/github.tf)).
- The four repository variables of the [pipeline README §6](../../../pipelines/devops/scaleup/README.md#6-one-time-setup): `AWS_REGION`, `AWS_BUILD_ROLE_ARN`, `ECR_REGISTRY`, `ECR_REPOSITORY`.
- The `main` ruleset: one approval, stale reviews dismissed, last-push approval, conversations resolved, the `ci-ok` check from GitHub Actions, and no deletion or force push.

### 3.3 `envs/<env>/platform`: one environment

**KMS key** ([`modules/environment/kms.tf`](./modules/environment/kms.tf)). Rotated yearly. It encrypts Kubernetes Secrets (envelope encryption), the control-plane log group and the VPC flow-log group. The key policy lets CloudWatch Logs use it for this account's log groups only.

**Network** ([`modules/network`](./modules/network/main.tf)).

| Setting | Staging (`10.10.0.0/16`) | Production (`10.20.0.0/16`) |
|---|---|---|
| Zones | 3, by **zone ID** (`cac1-az1`, `cac1-az2`, `cac1-az4`) | Same |
| Private subnets (nodes, pods) | 3 × `/20` | Same |
| Public subnets (load balancers, NAT) | 3 × `/24` | Same |
| NAT gateways | 1 (an AZ outage in staging is acceptable) | 3 (losing a zone does not cut egress) |

- Zone **IDs**, not names, because names map to different physical zones in each AWS account. A fixed list also cannot silently grow when AWS opens a new zone; a postcondition fails the plan if a listed zone is unavailable.
- The default security group has no rules. Flow logs record every accepted and rejected flow into an encrypted log group (90 days).

**EKS in Auto Mode** ([`modules/eks`](./modules/eks/main.tf)).
- AWS runs the nodes (Bottlerocket, replaced at least every 21 days), block storage, load balancing and the core add-ons. The platform team runs no node groups and does no add-on upgrades.
- Kubernetes 1.36, in standard support; upgrade staging first. `upgrade_policy = STANDARD`, so a version that leaves standard support is upgraded rather than billed for extended support.
- Secrets envelope-encrypted with the environment key. All five control-plane log types are on: the scheduler and controller-manager logs explain a pod that never starts.
- Authentication mode `API` (access entries only, no `aws-auth` ConfigMap), and the cluster creator gets **no** implicit admin.
- `deletion_protection = true` in production.

| Access entry | Access policy | Scope |
|---|---|---|
| `terraform-apply-<env>` | `AmazonEKSClusterAdminPolicy` | Cluster |
| `terraform-plan` | `AmazonEKSViewPolicy` (no Secrets) | Cluster |
| `deploy-<env>` | `AmazonEKSEditPolicy` | Namespace `app` |

**`deploy-<env>` role.**
- Trusted for `environment:<env>` of the application repository only. Its only IAM permission is `eks:DescribeCluster` on its own cluster, enough for `aws eks update-kubeconfig`.
- What it can do inside the cluster is the access entry: edit namespace `app`. It cannot create namespaces, touch RBAC or read other namespaces.

**GitHub environment `<env>`** of the application repository ([`modules/environment/github.tf`](./modules/environment/github.tf)).
- Deploys from `main` only, and admins cannot bypass.
- Production gets the reviewers from `PRODUCTION_REVIEWERS` and *prevent self-review*.
- Variables: `AWS_DEPLOY_ROLE_ARN`, `EKS_CLUSTER`, `APP_URL`.

### 3.4 `envs/<env>/cluster`: platform-owned Kubernetes objects

A separate root, because a Kubernetes provider configured from a cluster created in the same run cannot plan before that cluster exists. It connects with a short-lived token (`aws eks get-token`) from whichever role runs Terraform, which the access entries above authorise.

[`modules/app-namespace`](./modules/app-namespace/main.tf) creates:
- Namespace `app`, with Pod Security Admission `restricted` (enforce, audit, warn). The pipeline's chart and its `helm test` pod already comply.
- A ResourceQuota: production 4 CPU and 8 GiB requested, 16 GiB limit, 50 pods; staging 2 CPU, 4 GiB, 8 GiB and 20 pods.
- A LimitRange, so a pod without requests (a debug pod, say) is not rejected by the quota.

The pipeline deploys into this namespace with `helm upgrade --install` **without** `--create-namespace`: it can edit the namespace, not create it.

## 4. Security model

| Threat | Control |
|---|---|
| A leaked long-lived key | None exists, in AWS or GitHub. Every AWS credential is a one-hour STS session from an OIDC token, and every GitHub credential is a one-hour App installation token |
| Another repository, or a deleted and recreated one, using this trust | Exact subjects in the immutable format carry numeric owner and repository IDs |
| A pull request changing infrastructure | Pull requests get `terraform-plan` (read-only) and the **read-only** GitHub App. The writing App's key is a secret of the `infra-*` environments, so a pull request that edits the workflow still cannot reach it |
| An apply nobody reviewed | Applies run only in `infra-<scope>` environments, from `main`. Production needs a reviewer other than the author. The saved plan is applied, and Terraform refuses it if the state changed after it was made |
| CI widening its own permissions | The platform boundary: no role without it, no IAM write outside `/platform/`, no change to `/terraform/` roles. Bootstrap is applied by an administrator only |
| Staging's pipeline or Terraform touching production | Separate deploy roles, environments and access entries. The staging apply role is denied every resource tagged `production` and production's state prefix |
| A deploy escaping its namespace | `AmazonEKSEditPolicy` scoped to `app`; no RBAC, no cluster-scoped objects, Pod Security `restricted` |
| Losing or corrupting the state | Versioned, KMS-encrypted, deletion prevented by Terraform and by the boundary; previous versions are restorable |
| Deleting a production cluster by accident | `deletion_protection = true`; deleting takes one reviewed change to lift it, then a second to delete |

**Residual risks, stated.**
- **One account.** Tag-based denies are containment, not isolation. They rely on the `environment` tag, which every root sets through provider `default_tags`, and on each service supporting `aws:ResourceTag`. Most do; some actions do not. [Enterprise](../enterprise/README.md) puts each environment in its own account.
- `PowerUserAccess` is broad by design: it covers whatever the stack needs next quarter. The boundary and the tag denies, not this policy, are what limit an apply role.
- The plan role can read every state file, and state can contain sensitive values. Nothing in this stack stores a secret (no passwords, no keys); keep it that way, or use write-only arguments for anything that must be set.
- The cluster API endpoint is public, so GitHub-hosted runners can reach it. Every request is still IAM-authenticated and authorised by access entries. Restrict `public_access_cidrs` if CI runs from known addresses.
- The GitHub App tokens cannot be narrowed in the workflow (§8). The two Apps' installation permissions are the control: read for one, write for the other, installed on the application repository only.

## 5. Repository contract

```text
.                                    # the infrastructure repository
├── .github/
│   ├── workflows/terraform.yml      # check · plan matrix · apply chain · terraform-ok
│   ├── workflows/_root.yml          # plan one root; apply that plan behind infra-<scope>
│   └── dependabot.yml               # providers and actions, weekly, 7-day cooldown
├── bootstrap/                       # applied by an administrator
├── global/                          # ECR, build role, app repository settings
├── envs/
│   ├── staging/{platform,cluster}/
│   └── production/{platform,cluster}/
├── modules/                         # environment, network, eks, github-oidc-role, app-namespace
├── tests/mocks/aws.tfmock.hcl       # shared mock values for terraform test
└── .tflint.hcl
```

| Item | Expectation |
|---|---|
| `.terraform.lock.hcl` in every root | Committed. CI runs `init -lockfile=readonly`, so a provider upgrade is always a reviewed change. Hashes cover Linux, macOS and Windows on amd64 and arm64 |
| Modules | No lock files (they belong to roots) |
| `*.tfvars` | None committed. Shared identifiers come from repository variables set by bootstrap; what differs per environment is code in `envs/<env>/*/main.tf` |
| Names in bootstrap | A contract: other roots rebuild the role, boundary and provider ARNs from the account ID and these names. A bootstrap test fails if they change |

**Variables of this repository** (set by bootstrap): `AWS_REGION`, `TF_STATE_BUCKET`, `TF_PLAN_ROLE_ARN`, `APP_REPOSITORY` (JSON), `OIDC_SUBJECT_FORMAT`, `PRODUCTION_REVIEWERS` (JSON). Per `infra-<scope>` environment: `TF_APPLY_ROLE_ARN`. Set by hand: `GH_PLAN_APP_CLIENT_ID`, `GH_APPLY_APP_CLIENT_ID`.

**Secrets of this repository** (set by hand, never in Terraform, so never in state): `GH_PLAN_APP_KEY` at repository level, and `GH_APPLY_APP_KEY` on each `infra-*` environment.

## 6. One-time setup

### Values to replace

The values committed in this example are not yours. Each one ends with an `# EXAMPLE` comment. Replace the value, then delete the comment. Until every one is gone, the apply job stops at its first step, **No example values left**, before it asks for any credential, and prints the lines that remain.

| File | Values | Where to find yours |
|---|---|---|
| `envs/staging/platform/main.tf`, `envs/production/platform/main.tf` | `app_url` | Your application's address in that environment. It becomes the environment variable `APP_URL`: the link GitHub shows on each deployment to that environment. The smoke test runs inside the cluster (`helm test`) and does not call it |


### 6.1 Bootstrap (an administrator, once)

```bash
REGION=ca-central-1
BUCKET="acme-tfstate-$(aws sts get-caller-identity --query Account --output text)"

# The one resource Terraform cannot create for itself: where its state lives.
aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
  --create-bucket-configuration LocationConstraint="$REGION"
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

```bash
cd bootstrap
export GITHUB_TOKEN="$(gh auth token)"   # an administrator of both repositories
terraform init -backend-config="bucket=${BUCKET}" -backend-config="region=${REGION}"
terraform apply \
  -var="state_bucket=${BUCKET}" -var="region=${REGION}" \
  -var="infra_repository=$(gh api repos/OWNER/INFRA --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')" \
  -var="app_repository=$(gh api repos/OWNER/APP --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')" \
  -var='production_reviewers={"teams": [TEAM_ID]}'
```

The first apply imports the bucket and settles its settings. It creates the key, the OIDC provider, the boundary and the four Terraform roles, then this repository's environments, variables and ruleset. Its own state goes to `s3://<bucket>/bootstrap/`.

Team IDs: `gh api orgs/OWNER/teams/TEAM --jq .id`. For a repository created before 2026-07-15 that has not opted in to immutable subjects, add `-var=subject_format=legacy`.

### 6.2 Two GitHub Apps

Two Apps, because a pull request can edit the workflow, so any key a pull-request job can reach must be unable to write.

| App | Repository permissions | Installed on | Credentials |
|---|---|---|---|
| `infra-reader` | Administration, Environments, Variables: **read**; Metadata: read | The application repository | Client ID → variable `GH_PLAN_APP_CLIENT_ID`; private key → **repository** secret `GH_PLAN_APP_KEY` |
| `infra-writer` | Administration, Environments, Variables: **read and write**; Metadata: read | The application repository | Client ID → variable `GH_APPLY_APP_CLIENT_ID`; private key → secret `GH_APPLY_APP_KEY` on **each `infra-*` environment** |

### 6.3 First apply

Run **Actions → terraform → Run workflow** on `main`. The chain applies `global`, then staging (`platform`, `cluster`), then production (`platform`, `cluster`), and production waits for its reviewer. A cluster takes about 15 minutes.

Pull-request plans of the `cluster` roots need their cluster, so open the first pull request after this run.

After this run, the application repository has its variables, environments and ruleset. The pipeline's `release.yml` can build, push and deploy with nothing else configured. A test fails if the variables ever stop matching what the pipeline reads.

## 7. Operating it

| Task | How |
|---|---|
| Change infrastructure | Pull request → read the five plans in the job summaries → merge → the chain plans each root again on `main` and applies that saved plan behind its environment; production waits for a reviewer |
| Upgrade Kubernetes | Change `kubernetes_version` in `envs/staging/platform/main.tf`, merge, check staging; then production in a second pull request |
| Give a workload an AWS permission | Add a role in `/platform/` with EKS Pod Identity (the node role already allows `eks-auth:AssumeRoleForPodIdentity`); the boundary applies to it automatically |
| Upgrade a provider | Accept Dependabot's pull request, or `terraform init -upgrade` and `terraform providers lock -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64` in every root |
| An apply was not approved in time | The saved plan expires with the run; re-run the workflow on `main` and it plans again |
| Restore a bad state | `aws s3api list-object-versions --bucket <bucket> --prefix staging/platform/`; copy the previous version over the current one with the workflow stopped |
| Change a Terraform role or the boundary | A pull request to `bootstrap/`, reviewed, then applied by an administrator. CI checks and tests it but never applies it |

## 8. Design decisions and trade-offs

| Decision | Why | Cost |
|---|---|---|
| Infrastructure in its own repository | Different reviewers. The application's contributors cannot merge infrastructure. Applies have their own history | Two repositories to keep in step; the pipeline contract (variables) is tested here |
| One state per root, one prefix per scope | A staging change cannot lock, read or corrupt production's state; small plans | Order between roots is the workflow's job (`needs:`) |
| `platform` and `cluster` as separate roots | Kubernetes objects need an existing cluster to plan | Five applies per change on `main` instead of three |
| Plan on `main` with the read-only role, apply the saved plan | The reviewer approves the plan they read. Terraform refuses to apply it if the state moved | The plan file holds planned values; it is a 3-day artefact of a private repository |
| Names as a contract instead of passing ARNs | A pull-request plan sees the same ARNs as an apply, without environment variables only an approved job could read | Renaming a role in bootstrap breaks the other roots; a test guards the names |
| `PowerUserAccess` plus a boundary, rather than hand-written least privilege | EKS Auto Mode, VPC, KMS and ECR need hundreds of actions that change with AWS releases; a boundary is stable | The apply roles are broad inside their scope. The tag denies and separate accounts at Enterprise narrow that |
| Two GitHub Apps, tokens not narrowed in the workflow | `actions/create-github-app-token` v3.4.0 has no input for the Variables permission; narrowing to the others would drop it. The Apps' own permissions are the control (recorded inline for zizmor) | Two Apps to create and rotate |
| AWS-managed key for ECR | Pull and push are decided by IAM, not by the key; images hold no secrets | No key-level audit of image pulls (recorded inline for Trivy) |
| 90-day log retention | Operational logs; cost grows with five control-plane log types | Long-term retention belongs to the log archive of [DevSecOps · Scale-up](../../devsecops/scaleup/README.md) (recorded inline for Checkov) |
| No database | The pipeline's chart has none: its PostgreSQL exists only as a CI service container | Add RDS when the application needs one; the boundary and the tag denies already cover it |

## 9. When to move to the next tier

Move to [Enterprise](../enterprise/README.md) when:

- an incident in staging must not be able to reach production at all, which means separate AWS accounts, not tags;
- several services and teams deploy to shared clusters, and pushing with Helm from CI gives way to GitOps;
- policies (allowed instance types, required tags, no public endpoints) must be enforced on every plan, not remembered in review;
- infrastructure changes are frequent enough that merges collide and drift between applies goes unnoticed.

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (6 roots, 5 modules; aws 6.75.0, github 6.13.0, kubernetes 3.6.0; Terraform 1.17.3) | Valid |
| TFLint 0.66 (`terraform` preset `all`, AWS ruleset 0.50) | No issues |
| Trivy 0.77 `config` | No findings. Accepted inline with reasons: AWS-0040/0041 (public EKS endpoint), AWS-0057 (boundary `Allow *`), AWS-0089 (no S3 access logs), AWS-0033 (ECR AWS-managed key) |
| Checkov 3.4.15 | 217 passed, 0 failed, 29 skipped inline with reasons. The boundary's `Allow *` accounts for 9, the public endpoint for 2. Two are Checkov limitations: CKV_AWS_393 does not parse GitHub's immutable subject format, and CKV_AWS_339's version list ends at 1.35 |
| `terraform test` | 47 passed. Modules: github-oidc-role 7, network 7, eks 8, environment 6, app-namespace 2. Roots: bootstrap 8, global 5, one per environment root 4 |
| actionlint, zizmor | Clean; one accepted inline (`github-app`, §8) |

The tests cover:
- exact subjects in both formats;
- the trust of every role;
- the per-prefix state policy and the boundary's denies;
- staging's deny on production;
- environment gates and reviewers;
- that the outputs are exactly the pipeline's variables;
- that zones are placed by ID and that a missing one fails the plan;
- the access entries and the namespace guardrails.

Two deliberate regressions were run against the tests. Binding `deploy-production` to `main` instead of its environment fails `deploy_role_trusts_its_environment_only`, and removing staging's tag deny fails `staging_cannot_touch_other_scopes`. The tests also caught two real defects while the stack was written; both were fixed in the design:
- a `count` that depended on an ARN unknown until apply;
- a `for_each` keyed by a role ARN.

**Not validated, and what to watch for on a first apply:**
- Mock providers do not reproduce AWS's IAM evaluation. The boundary and the tag denies are checked as documents, not simulated. Run the IAM policy simulator, or `aws iam simulate-principal-policy`, on the apply roles before relying on them.
- EKS Auto Mode needs the cluster role's managed policies to propagate. If the first cluster apply fails on node creation, re-run it.
- The first pull request after bring-up is the first time the plan role refreshes a real cluster through its access entry.
- Zone IDs default to `ca-central-1`. In another region, set `availability_zone_ids` in `modules/environment` (or pass them through).

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check (incl. Checkov SARIF), plan matrix on pull requests, ordered apply chain on `main`, `terraform-ok` |
| [`.github/workflows/_root.yml`](./.github/workflows/_root.yml) | Plan one root; apply the saved plan behind `infra-<scope>` |
| [`bootstrap/state.tf`](./bootstrap/state.tf) | State bucket (adopted), its key, policy and lifecycle |
| [`bootstrap/boundary.tf`](./bootstrap/boundary.tf) | The platform permissions boundary |
| [`bootstrap/main.tf`](./bootstrap/main.tf) | `terraform-plan` and `terraform-apply-<scope>` |
| [`bootstrap/github.tf`](./bootstrap/github.tf) | This repository's environments, variables and ruleset |
| [`global/ecr.tf`](./global/ecr.tf), [`global/main.tf`](./global/main.tf), [`global/github.tf`](./global/github.tf) | Registry, build role, application repository settings |
| [`envs/staging/platform/main.tf`](./envs/staging/platform/main.tf), [`envs/production/platform/main.tf`](./envs/production/platform/main.tf) | What differs between environments |
| [`modules/environment`](./modules/environment/main.tf) | One environment: key, network, cluster, deploy role, GitHub environment |
| [`modules/network`](./modules/network/main.tf), [`modules/eks`](./modules/eks/main.tf) | VPC and EKS Auto Mode |
| [`modules/github-oidc-role`](./modules/github-oidc-role/main.tf) | A role trusted for exact GitHub subjects |
| [`modules/app-namespace`](./modules/app-namespace/main.tf) | Namespace, Pod Security, quota, defaults |
| [`tests/mocks/aws.tfmock.hcl`](./tests/mocks/aws.tfmock.hcl) | Shared mock values |
