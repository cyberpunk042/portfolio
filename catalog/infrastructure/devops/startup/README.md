# DevOps · Startup — a Cloud Run service and its keyless delivery, as code

**What this is.** The Terraform code that creates, on Google Cloud, everything the [DevOps · Startup pipeline](../../../pipelines/devops/startup/README.md) deploys to and signs in with. That is the container registry, the Cloud Run service, the identities the pipeline uses, and the trust between GitHub and Google that replaces keys.

**The problem it solves.** The pipeline's setup section asks you to type a series of `gcloud` commands. Done by hand, that setup cannot be reviewed, is easy to get subtly wrong (a permission too wide, a branch not restricted), and cannot be recreated if the project is lost. Small teams also tend to give CI broad rights "to make it work", which means anyone who can change a workflow can take over the project.

**How it works**, in three steps:

1. **An administrator runs the bootstrap once.** It takes over the state bucket you created with one `gcloud` command. It creates the link that lets GitHub runs from this one repository sign in to Google. And it creates two identities for Terraform itself: one that can only read, for pull requests, and one that can change things, for `main` only. The second cannot give itself, or anyone else, more power than deploying.
2. **Pull requests show a plan.** A change to the `infra/` folder gets a read-only plan in the job summary, so the reviewer sees exactly what will change.
3. **`main` applies it.** After merge, the workflow applies the change: the image registry, the service, and the identities the delivery pipeline and the running service use. Terraform owns the service's settings; the delivery pipeline owns which image runs, so neither undoes the other.

**What you need:** a Google Cloud project, an administrator able to run the bootstrap once, the `terraform` and `gcloud` command-line tools, and the GitHub steps in §6. **What you get:** the whole setup reviewed and reproducible, no service-account key anywhere, and CI that can deploy but cannot raise its own permissions.

The infrastructure behind the [DevOps · Startup pipeline](../../../pipelines/devops/startup/README.md): everything its "One-time setup" section asked you to create by hand with `gcloud`, written as Terraform. The same repository holds the application, its delivery pipeline and this code.

> **Status: executed.** Applied to a new Google Cloud project on 2026-12-21 by following the [tutorial](./TUTORIAL.md): the bootstrap by hand, this root by its workflow through OIDC, then a pull request planned with the read-only identity. The run, its logs and what it found are in [cyberpunk042/devops-startup-demo](https://github.com/cyberpunk042/devops-startup-demo). Every change is still formatted, validated against the real `hashicorp/google` 8.12 schema, linted with TFLint, scanned with Trivy and unit-tested with `terraform test` against mock providers ([§10](#10-validation-and-known-limitations)).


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
| Cloud Audit Logs, Data Access logs | Google's record of who did what. Data Access logs record each read and write of an object, such as Terraform reading or writing the state. |
| Root (root module) | A folder Terraform is run in, with its own state. Separate roots can be applied by different people, at different times, with different permissions. |
| Bootstrap | The root an administrator applies once by hand: it creates what CI needs before CI can run Terraform itself, such as the identities CI uses. |
| Provider, lock file | A provider is the Terraform plugin for one platform (Google Cloud, Amazon Web Services, GitHub). The lock file `.terraform.lock.hcl` records their exact versions and checksums. |
| `terraform test`, mock provider | Terraform's built-in unit tests. A mock provider answers instead of the real cloud, so the tests run without an account. |
| TFLint, Trivy | Checks run on the Terraform files: TFLint for mistakes and conventions, Trivy for insecure settings. |
| CI (continuous integration) | Checking every change automatically as soon as it is proposed; here, the workflow that plans and applies this Terraform. |
| Pull request (PR) | A proposed change to `main`, reviewed and checked before it is merged. |
| OIDC (OpenID Connect) | The standard GitHub uses to give each run a signed, short-lived token saying which repository and branch it comes from. The cloud exchanges it for temporary credentials, so no key is stored. |
| Workload Identity pool and provider | Google's side of OIDC: the provider accepts GitHub's tokens only from this repository, identified by its numeric ID, so a renamed or recreated repository cannot reuse the trust. |
| Service account; `tf-plan`, `tf-apply`, `gha-deployer`, `web-runtime` | Google identities for programs. Terraform plans as `tf-plan` (read-only) and applies as `tf-apply`; the delivery pipeline deploys as `gha-deployer`; the service runs as `web-runtime`. |
| IAM (Identity and Access Management) condition | A rule attached to a permission. Here it limits `tf-apply` to granting one role, `roles/run.developer`, and nothing else. |
| Artifact Registry, immutable tags | Google's image registry. Immutable tags cannot be moved to another image once set. |
| Cloud Run, revision | Google's service that runs containers without managing servers. Each deployment creates a revision; traffic can be split between revisions. |
| GitHub environment, ruleset | An environment (`infrastructure`) records every apply and can require reviewers. A ruleset is the set of rules on `main`, such as required checks. |
| AWS (Amazon Web Services), GCP (Google Cloud Platform) | Amazon's and Google's clouds. |
| CMEK (customer-managed encryption keys) | Encryption with keys the company controls, instead of Google-managed ones. This stack keeps Google-managed keys for the state on purpose (§8); the scanner finding that flags it is accepted inline. |
| Scanner rule IDs (e.g. GCP-0066 (a Trivy rule)) | Identifiers of individual Trivy or Checkov rules. An accepted finding is recorded next to the code it concerns, with its reason. |

## 1. Who this is for

| Aspect | Detail |
|---|---|
| Team | 1–15 engineers, one product, nobody dedicated to infrastructure |
| Cloud | One Google Cloud project per product |
| Repository | One: the application, its pipeline (`ci-cd.yml`) and its infrastructure (`infra/`) |
| Wants | Nothing created by hand that cannot be recreated; no service-account keys anywhere; a change to infrastructure reviewed like a change to code |
| Does not need yet | Several environments, an approval step for infrastructure, policy as code |

## 2. Infrastructure at a glance

```mermaid
flowchart LR
  subgraph GitHub["GitHub repository"]
    pipe["ci-cd.yml<br/>(delivery)"]
    tf["terraform.yml<br/>(infrastructure)"]
  end
  subgraph GCP["Google Cloud project"]
    wif["Workload Identity pool<br/>bound to repository ID"]
    plan["tf-plan<br/>read-only"]
    apply["tf-apply<br/>main only"]
    dep["gha-deployer<br/>main only"]
    ar["Artifact Registry<br/>apps (immutable tags)"]
    run["Cloud Run<br/>web"]
    rt["web-runtime"]
    gcs["State bucket<br/>(versioned)"]
  end
  tf -- "pull request" --> wif --> plan
  tf -- "main" --> wif --> apply
  pipe -- "main" --> wif --> dep
  dep -- push --> ar
  dep -- "new revision" --> run
  run -- "runs as" --> rt
  plan -. read .-> gcs
  apply -- "read / write" --> gcs
```

| Root | Applied by | Resources |
|---|---|---|
| `infra/bootstrap` | An administrator, once | APIs, state bucket (adopted), audit logging of every object read and write, Workload Identity pool and provider, `tf-plan`, `tf-apply` and their bindings |
| `infra` | The `terraform` workflow, on `main` | Artifact Registry, `gha-deployer`, `web-runtime`, Cloud Run service, public invoker binding |

## 3. Resource walkthrough

### 3.1 `infra/bootstrap`: what Terraform needs before it can run

**State bucket** ([`state.tf`](./infra/bootstrap/state.tf)).
- Created once with `gcloud` (it must exist before `terraform init`), then adopted by an `import` block on the first apply. From then on Terraform enforces its settings like any other resource.
- Versioning means a corrupted state can be restored from the previous object generation. Uniform access and enforced public-access prevention keep it private. `deletion_policy = "PREVENT"` and `prevent_destroy` mean neither Google nor Terraform will delete it.

**Access log** ([`audit.tf`](./infra/bootstrap/audit.tf)).
- Every read and write of an object in the project's buckets, the state included, is recorded in Cloud Audit Logs (Data Access logs for Cloud Storage). So you can answer "who read or changed the state, and when?".
- Google recommends these logs over a per-bucket usage-log bucket, which is delivered hourly with no guarantee of completeness.
- It lives in bootstrap because it changes the project's IAM policy, which only the administrator may do. Data Access logs are billed by volume beyond Cloud Logging's free allotment; here that is mostly the pipeline's state reads and writes.

**Workload Identity pool and provider** ([`main.tf`](./infra/bootstrap/main.tf)).
- The provider accepts only tokens whose `repository_owner_id` and `repository_id` are this repository's numeric IDs. Names are deliberately not used: since July 2026 GitHub treats name-based subjects as recyclable and issues [immutable subjects](https://docs.github.com/en/actions/reference/security/oidc#immutable-subject-claims) to new repositories. A condition on IDs works with both formats and survives a rename.
- The mapping also builds `attribute.repository_ref = repository_id@ref`. A binding to `…/attribute.repository_ref/<id>@refs/heads/main` therefore means "this repository **and** the `main` branch" in a single principal set.

**Terraform's two identities.**

| Identity | Impersonable from | Can do |
|---|---|---|
| `tf-plan` | Any ref of the repository (pull requests) | `roles/viewer`, `roles/iam.securityReviewer` (a plan must read IAM policies), read the state objects |
| `tf-apply` | `refs/heads/main` only | The admin roles for what the stack creates (Artifact Registry, service accounts, Cloud Run, APIs), write the state, and `projectIamAdmin` **with a condition** |

The condition on `projectIamAdmin` is the important one. Managing project IAM normally means being able to grant any role, Owner included, to anyone, yourself included. Here Google evaluates, on every `setIamPolicy` call:

```text
api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly(["roles/run.developer"])
```

`tf-apply` can grant or revoke `roles/run.developer` and nothing else. The list is the `grantable_project_roles` variable, so widening it is a reviewed change to bootstrap, applied by an administrator, never by CI.

### 3.2 `infra`: what the pipeline deploys to

**Artifact Registry `apps`** ([`registry.tf`](./infra/registry.tf)).
- **Immutable tags.** The pipeline tags each image with its commit SHA and deploys by digest, so no tag ever needs to move, and moving one is refused.
- **Cleanup policies.** The 30 most recent images are kept for rollbacks (`KEEP` wins over `DELETE`). Untagged images are deleted after 14 days, everything else after 90 days.

**Identities** ([`iam.tf`](./infra/iam.tf)).

| Service account | Role | Scope |
|---|---|---|
| `web-runtime` | none | What the service runs as. It gets roles only when the code needs one (for example Secret Manager access) |
| `gha-deployer` | `roles/run.developer` | Project (Google has no narrower scope for deploying revisions) |
| | `roles/artifactregistry.writer` | The `apps` repository only |
| | `roles/iam.serviceAccountUser` | `web-runtime` only (to deploy revisions that run as it) |
| | `roles/iam.workloadIdentityUser` | Granted to `refs/heads/main` of this repository only |

These are the bindings of the pipeline README's §6.1, with one difference. The pipeline README binds the deployer to `attribute.repository/<owner>/<repo>`, a name; this stack binds it to the repository ID and the `main` ref.

**Cloud Run service `web`** ([`main.tf`](./infra/main.tf)).

| Owned by Terraform | Owned by the pipeline |
|---|---|
| Name, region, ingress, runtime identity | The container image |
| Scaling (0 to `max_instances`, a cost ceiling) | Revisions and their names |
| CPU and memory, request concurrency, timeout | Traffic split and tags (`candidate`) |
| Deletion protection | Labels the deploy action adds |

The split is enforced by `lifecycle.ignore_changes` on the pipeline's fields. Without it, every `terraform apply` would roll production back to the placeholder image. The first revision is Google's public `hello` image, because the pipeline's dark deploy (`no_traffic`) needs a service that already exists.

**Public access.** `var.public = true` (the default) grants `roles/run.invoker` to `allUsers`, which is what a public website or API needs. Set it to `false` for an internal service; callers then need `roles/run.invoker` themselves.

## 4. Security model

| Threat | Control |
|---|---|
| A leaked long-lived key | None exists. CI exchanges a short-lived GitHub OIDC token for a short-lived Google token |
| Another repository, or a renamed or recreated one, using this trust | The provider's condition tests numeric owner and repository IDs |
| A pull request changing infrastructure before review | Pull requests can only impersonate `tf-plan` (read-only). The plan runs with `-lock=false` because it cannot write the lock either |
| A pull request deploying the application | `gha-deployer` is bound to `refs/heads/main` only |
| CI escalating its own privileges | `tf-apply` can grant `roles/run.developer` only. Bootstrap, which defines that limit, is never applied by CI |
| Losing or corrupting the state | Versioned bucket, deletion prevented in Google and in Terraform |
| Deleting the service by accident | `deletion_protection = true`: a destroy fails until it is set to `false` in a reviewed change |
| A moved image tag deploying unreviewed code | Immutable tags; the pipeline deploys by digest anyway |

**Residual risks, stated.**
- `roles/run.developer` is project-wide in Google's model. In a project with several services, the deployer can deploy all of them. One product per project, as here, keeps that honest.
- `tf-apply` holds `roles/iam.serviceAccountAdmin`, so it can create service accounts and set IAM policies **on service accounts**. That is what the stack needs. The project-level IAM it can change is limited as described above.
- Anyone who can push to `main` can change infrastructure. The `main` ruleset (§6.4) is therefore part of the security model, not a convenience.

## 5. Repository contract

```text
.
├── .github/workflows/
│   ├── ci-cd.yml          # the delivery pipeline (from the pipeline catalogue)
│   └── terraform.yml      # this folder's workflow
├── infra/
│   ├── bootstrap/         # applied once by an administrator
│   ├── tests/             # terraform test, mock providers
│   ├── *.tf               # the application stack
│   ├── .terraform.lock.hcl
│   └── .tflint.hcl
└── src/ …                 # the application
```

| Item | Expectation |
|---|---|
| `infra/.terraform.lock.hcl`, `infra/bootstrap/.terraform.lock.hcl` | Committed. CI runs `init -lockfile=readonly`, so a provider upgrade is always a reviewed change. Hashes cover Linux, macOS and Windows |
| `terraform.tfvars` | Never committed; local plans use a copy of [`terraform.tfvars.example`](./infra/terraform.tfvars.example) |

## 6. One-time setup

### 6.1 Bootstrap (an administrator, once)

```bash
PROJECT_ID=my-project
REGION=northamerica-northeast1
BUCKET="${PROJECT_ID}-tfstate"

# The one resource Terraform cannot create for itself: where its state lives.
gcloud storage buckets create "gs://${BUCKET}" --project="$PROJECT_ID" --location="$REGION" \
  --uniform-bucket-level-access --public-access-prevention

gcloud auth application-default login
cd infra/bootstrap
terraform init -backend-config="bucket=${BUCKET}"
terraform apply \
  -var="project_id=${PROJECT_ID}" -var="region=${REGION}" -var="state_bucket=${BUCKET}" \
  -var="github_repository=$(gh api repos/OWNER/REPO --jq '{owner: .owner.login, name: .name, owner_id: .owner.id, id: .id}')"
```

The first apply imports the bucket and settles its settings (versioning, lifecycle). It then creates the pool, the provider and Terraform's two identities. Its own state goes to `gs://<bucket>/bootstrap/`.

### 6.2 GitHub environment and variables

1. Create the environment **`infrastructure`**, restricted to `main`. It records every apply, and reviewers can be added later without editing the workflow.
2. Set the repository variables from `terraform output -json github_variables`. They are identifiers, not secrets:

```bash
terraform output -json github_variables | jq -r 'to_entries[] | "\(.key) \(.value)"' |
  while read -r name value; do gh variable set "$name" --body "$value"; done
```

### 6.3 First application apply

Merge any change under `infra/` (or run the workflow manually on `main`). The `apply` job creates the registry, the identities and the service. Then copy its outputs into the variables the **delivery pipeline** reads, again with `gh variable set`:

```bash
terraform -chdir=infra output -json github_variables   # GCP_DEPLOY_SA, CLOUD_RUN_RUNTIME_SA, …
```

These are exactly the variables of the [pipeline README §6.2](../../../pipelines/devops/startup/README.md#62-github-repository-variables). A unit test fails if the names ever drift.

### 6.4 Ruleset on `main`

Require a pull request with one approval and the **`Format, validate, test, lint, scan`** check (plus the pipeline's `verify`). Block force pushes.

## 7. Operating it

| Task | How |
|---|---|
| Change infrastructure | Pull request → read the plan in the job summary → merge → `apply` runs on `main` |
| Give the service access to something (e.g. a secret) | Grant the role to `web-runtime` on that one resource in `iam.tf` |
| Grant a new project-level role from the stack | Add it to bootstrap's `grantable_project_roles` (an administrator applies it), then use it in the stack |
| Upgrade a provider | `terraform init -upgrade` locally, then regenerate the lock file for all platforms (`terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 …`). Commit both and read the plan |
| Restore a bad state | `gcloud storage ls -a gs://<bucket>/app/` lists the generations; copy the previous one over the current one with the workflow stopped |
| Delete the service on purpose | Set `deletion_protection = false` in one reviewed change, apply, then remove the resource in a second |

## 8. Design decisions and trade-offs

| Decision | Why | Cost |
|---|---|---|
| One repository for application and infrastructure | One team. One review flow. One Workload Identity provider serves both workflows | Anyone who can merge application code can merge infrastructure code |
| `bootstrap` separate and manual | CI must not hold the power to change its own permissions | One manual step per project, documented above |
| Plan without the lock on pull requests | The plan identity stays strictly read-only | Two concurrent plans can both be "right" against a state that is about to change. `apply` re-plans under the lock, so nothing wrong is ever applied |
| Re-plan and apply in one job on `main` | One environment. The reviewer read the PR's plan of the same code | A state change between the PR and the merge is applied without a second human look. Scale-up applies a saved plan after an approval |
| Google-managed encryption for the state | No key to lose, rotate or pay for. Encrypted at rest anyway | No crypto-shredding and no key-level access audit. The inline `#trivy:ignore:GCP-0066` records this decision |
| No budget alert in Terraform | Budgets need billing-account permissions that `tf-apply` should not have | Create the budget in the billing console (two minutes) |

## 9. When to move to the next tier

Move to [Scale-up](../scaleup/README.md) when:

- you need a staging environment that is a real copy of production, with its own state;
- infrastructure changes need an approval step that is not the code review;
- several teams share the platform, and GitHub environments, reviewers and rulesets drift because they are clicked rather than declared;
- the PR plan and the applied plan must be provably the same.

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (both roots, google 8.12.0, Terraform 1.17.3) | Valid |
| TFLint 0.66 (`terraform` preset `all`, Google ruleset 0.41) | No issues |
| Trivy 0.77 `config` | No findings; one accepted and justified inline (GCP-0066, state bucket CMEK) |
| `terraform test` | bootstrap 7/7, application 7/7. They check the trust condition, the main-only bindings, the read-only plan identity, the IAM condition, state protection, the state access audit logs, registry settings, service shape, and that the outputs are exactly the pipeline's variables |
| actionlint, zizmor | Clean |

The tests were also checked against a deliberate regression: binding `tf-apply` to any ref instead of `main` fails `apply_identity_is_main_only` with its message.

**Run for real** (2026-12-21, [cyberpunk042/devops-startup-demo](https://github.com/cyberpunk042/devops-startup-demo)): the bootstrap applied on the first try (24 resources, the existing state bucket imported); this root applied from `main` through OIDC (10 resources); a pull request's plan ran as `tf-plan`. That plan found one real problem: every deploy set the service's `managed-by` label to `github-actions`, and Terraform set it back. The pipeline's deploy now leaves that label alone, and the next plan said `No changes`.

**Not covered by that run, and what to watch for on a first apply:**
- IAM propagation can take a minute. If the first application apply fails on `actAs`, re-run it (the real run did not need to).
- Projects created under an organisation policy that restricts `allUsers` (`iam.allowedPolicyMemberDomains`) refuse the public invoker binding. Set `public = false`, or ask for an exception for this service.
- Mock providers do not reproduce Google's API validation (for example, region-specific Cloud Run limits). `validate` catches schema errors, not API ones.

## 11. Files

| File | Purpose |
|---|---|
| [`.github/workflows/terraform.yml`](./.github/workflows/terraform.yml) | Check, plan on pull requests, apply on `main` |
| [`infra/bootstrap/state.tf`](./infra/bootstrap/state.tf) | State bucket, adopted with an `import` block |
| [`infra/bootstrap/audit.tf`](./infra/bootstrap/audit.tf) | Data Access audit logs for Cloud Storage: who read or wrote the state |
| [`infra/bootstrap/main.tf`](./infra/bootstrap/main.tf) | Workload Identity pool and provider, `tf-plan`, `tf-apply` |
| [`infra/bootstrap/services.tf`](./infra/bootstrap/services.tf) | Required APIs |
| [`infra/bootstrap/tests/bootstrap.tftest.hcl`](./infra/bootstrap/tests/bootstrap.tftest.hcl) | Bootstrap unit tests |
| [`infra/main.tf`](./infra/main.tf) | Cloud Run service and public invoker |
| [`infra/iam.tf`](./infra/iam.tf) | Runtime and deployer identities |
| [`infra/registry.tf`](./infra/registry.tf) | Artifact Registry with cleanup policies |
| [`infra/outputs.tf`](./infra/outputs.tf) | The pipeline's variables |
| [`infra/tests/app.tftest.hcl`](./infra/tests/app.tftest.hcl) | Application stack unit tests |
| [`infra/.tflint.hcl`](./infra/.tflint.hcl) | TFLint configuration |
