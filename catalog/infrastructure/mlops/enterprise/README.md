# MLOps · Enterprise — a project per trust boundary, private GPU clusters, ephemeral runners and GitOps serving, as code

**What this is.** The Terraform code, in its own repository, for everything the [MLOps · Enterprise pipeline](../../../pipelines/mlops/enterprise/README.md) runs on:

- four Google Cloud projects: security, ml, training and serving;
- a private Kubernetes cluster for GPU training, and another for serving models;
- the self-hosted GitHub runners inside them;
- Argo CD, deploying the model from the GitOps repository;
- the GitHub settings the pipeline relies on.

Changes to the serving side follow change control: ticket, freeze calendar, approval.

**The problem it solves.** An audited ML platform must show separation of duties in a form a reviewer can read: who can train, who can deploy, who can approve, and what each identity can touch. Training on GPUs means running your own CI machines, which become a target if they are long-lived or reachable from the internet. Keys must be under the company's control, a stolen token must not reach production data, and a manual change in the console must be noticed. Doing all of that by hand, across four projects and two clusters, is not reviewable.

**How it works**, in five steps:

1. **One project per trust boundary.** `security` holds the encryption keys, the Terraform state and every identity; `ml` holds the model registry, the training data and MLflow; `training` and `serving` each hold one private cluster. An administrator applies the bootstrap, which is the only place identities and keys are defined.
2. **Private clusters, short-lived runners.** Neither cluster has a public address; the only way in is an endpoint where Google checks identity before Kubernetes sees the request. The pipeline's runners are created inside them for one job and then destroyed; GPU machines start only when a training job needs one.
3. **Every plan is checked against written rules.** Conftest refuses, for example, a public cluster, a bucket without a company-managed key, an Owner or Editor grant, or deleting a cluster, key or database. `main` is reached through a merge queue.
4. **Training applies on merge; the rest under change control.** The training cluster and its runners are applied after each merge. The `ml` and `serving` parts are applied only through `production.yml`: a change ticket, the freeze calendar, and a change approver.
5. **Drift is reported every night.** Every part is planned read-only, and one GitHub issue lists what differs from the code.

**What you need:**

- a Google Cloud organisation where you can create four projects, and an administrator for the bootstrap;
- GitHub Apps for Terraform and for the two runner groups, and a GitOps repository;
- the setup in §6, applied in the order of §6.6.

**What you get:**

- the whole Enterprise ML platform from reviewed code, with separation of duties readable in Terraform;
- no public cluster endpoint, and keys under your control on every store;
- production changes only with a ticket and an approver;
- drift noticed the next morning.

The Google Cloud, GitHub and Kubernetes side of the [MLOps — Enterprise pipeline](../../../pipelines/mlops/enterprise/README.md). It lives in its own infrastructure repository, which the pipeline's repository never writes to.

- **Projects:** four Google Cloud projects, one per trust boundary:
  - `security`: keys, state and identities;
  - `ml`: model registry, DVC remote, MLflow and inference samples;
  - `training`: a private GKE cluster where pull requests train on GPU nodes;
  - `serving`: a private GKE cluster where KServe serves the model.
- **Runners:** the pipeline's two self-hosted runner groups are Actions Runner Controller scale sets with ephemeral, isolated runners in those clusters. Their GitHub App keys go from Secret Manager into the cluster and never pass through Terraform.
- **Delivery:** Argo CD syncs the model's InferenceServices from the GitOps repository and may create nothing else for them.
- **Change control:** every plan is checked against policies as code, and `main` is reached through a merge queue. Training is applied on merge; the `ml` and `serving` roots are applied only with a change ticket, outside freezes and after a change approver's review. Drift is reported every night.

> **Status:** statically validated (§10). Mock-provider tests, two misconfiguration scanners, policy tests and mutation tests ran; it has not been applied to a real organisation from this repository.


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
| Provider, lock file | A provider is the Terraform plugin for one platform (Google Cloud, Amazon Web Services, GitHub). The lock file `.terraform.lock.hcl` records their exact versions and checksums. |
| `terraform test`, mock provider | Terraform's built-in unit tests. A mock provider answers instead of the real cloud, so the tests run without an account. |
| TFLint, Trivy | Checks run on the Terraform files: TFLint for mistakes and conventions, Trivy for insecure settings. |
| CI (continuous integration) | Checking every change automatically as soon as it is proposed; here, the workflow that plans and applies this Terraform. |
| Pull request (PR) | A proposed change to `main`, reviewed and checked before it is merged. |
| OIDC (OpenID Connect) | The standard GitHub uses to give each run a signed, short-lived token saying which repository and branch it comes from. The cloud exchanges it for temporary credentials, so no key is stored. |
| Checkov | A second scanner for insecure settings, run next to Trivy; each catches things the other misses. |
| ML (machine learning), MLOps (machine-learning operations) | ML: software that learns its behaviour from data. MLOps: the practices that train, check, ship and watch models as reliably as ordinary code. |
| Project, trust boundary | A Google Cloud project is a unit of resources and permissions. A trust boundary is a line that a compromise on one side must not cross; here, one project each. |
| GCP (Google Cloud Platform), Workload Identity Federation, service account | Google's cloud; its side of OIDC, which accepts GitHub tokens only from chosen repositories; and the Google identities each job acts as. |
| Cloud KMS (Key Management Service), CMEK (customer-managed encryption keys) | KMS holds encryption keys. CMEK means data is encrypted with keys the company controls, here for every bucket, registry and database. |
| GKE (Google Kubernetes Engine), private cluster, DNS (Domain Name System) endpoint | Google's managed Kubernetes. A private cluster has no public address; the DNS endpoint is the only way in, and Google checks identity there first. |
| Node pool, GPUs (graphics processing units), NVIDIA (the GPU maker) L4 (its data-centre GPU model) | A node pool is a group of identical machines in a cluster. The `gpu` pool has NVIDIA L4 accelerators and scales from 0, so it costs nothing while idle. |
| ARC (Actions Runner Controller), runner scale set, ephemeral runner | ARC runs GitHub Actions runners as Kubernetes pods; a scale set is one runner group (`ml-training`, `ml-deploy`). Ephemeral: each runner takes one job and is destroyed. |
| Taint | A Kubernetes mark that keeps ordinary workloads off a node pool, here the runners' pool. |
| Argo CD, GitOps, AppProject | Argo CD applies what the GitOps repository says; an AppProject limits what it may create (here, only the model's InferenceServices). |
| KServe, InferenceService, CRDs (CustomResourceDefinitions) | KServe serves models on Kubernetes; an InferenceService is one model deployment. CRDs are how such object types are added to Kubernetes. |
| DVC (Data Version Control), MLflow | The training-data store and the model registry, as in [Scale-up](../scaleup/README.md). |
| Cloud SQL, HA (high availability) | Google's managed database, private, with a standby in a second zone. |
| VPC (Virtual Private Cloud), Cloud NAT, VPC Service Controls | A private network; NAT lets private machines reach out without being reachable; Service Controls draw a perimeter so stolen tokens cannot read data from outside (§9). |
| Secret Manager, CSI (Container Storage Interface) driver | Secret Manager stores the runner Apps' keys. The CSI driver can mount secrets as files; the runners need a Kubernetes Secret instead (§8). |
| RBAC (role-based access control), ABAC (attribute-based access control) | Kubernetes' current permission system, and its legacy one, which is disabled. |
| CA (certificate authority) | The issuer of a certificate. The DNS endpoint uses a public one, so no cluster certificate has to be handled. |
| Conftest, policy | Conftest checks each plan, as JSON, against rules written in the Rego language (§3.6). |
| Merge queue | A GitHub feature that tests approved pull requests combined with `main` before merging them. |
| Change ticket, freeze calendar, change approver | A ticket (`CHG` + 7 digits) records the request; the calendar ([`change-freezes.tsv`](./change-freezes.tsv)) lists periods with no changes, in UTC (Coordinated Universal Time); an approver who is not the author must accept. |
| Drift | A difference between the code and what exists, usually from a manual change. |
| GitHub App | An app installed with chosen permissions. Terraform uses a reader and a writer App; each runner group has its own App. |
| SSO (single sign-on), FQDN (fully qualified domain name) network policy | SSO is signing in through the company's identity provider; Argo CD here has no password at all: people are identified by Google IAM and Kubernetes RBAC. An FQDN policy limits network access by host name, listed as a next step. |
| CLI (command-line interface) | A program used from the terminal, such as `gcloud` or `argocd`. |
| CODEOWNERS (the code owners file) | A GitHub file naming who must approve changes to each path. |
| IAM (Identity and Access Management) | Google Cloud's permission system: who may do what on which resource. |
| Dataplane V2 (version 2) | GKE's network layer that enforces Kubernetes network policies and logs connections. |

---

## 1. Who this is for

| You are | You get |
|---|---|
| An ML platform team running the [Enterprise pipeline](../../../pipelines/mlops/enterprise/README.md) | Every resource, identity, runner group, GitHub setting and GitOps project it expects, under the names it uses (§5) |
| A security or model-risk reviewer | Separation of duties you can read in code: who can train, who can deploy, who can approve, and what each identity can do (§4) |
| Coming from [Scale-up](../scaleup/README.md) | Same contract and names, plus private clusters, self-hosted GPU runners, CMEK everywhere, GitOps serving and change control (§8) |

If one Cloud Run service and a prediction log are enough, [Startup](../startup/README.md) is the right size. If you do not need GPUs, self-hosted runners or a model risk review, [Scale-up](../scaleup/README.md) is.

---

## 2. Infrastructure at a glance

```
                     GitHub ─ OIDC ─► Workload Identity Federation (security project)
                       │                │ tf-plan (read-only) · tf-apply-{ml,training,serving} (one environment each)
                       │                │ ml-reader (any ref) · ml-trainer, ml-builder (main only)
                       ▼                ▼
 ┌─ security ─────────────────┐  ┌─ ml ─────────────────────────────────────────────────┐
 │ Cloud KMS: key ring mlops  │  │ Artifact Registry: models (immutable) · ghcr (cache)  │
 │   tfstate, ml-artifacts,   │  │ Buckets: dvc (add-only) · mlflow · inference          │
 │   ml-database, training,   │  │ MLflow on Cloud Run ─ proxy sidecar ─► Cloud SQL      │
 │   serving                  │  │   (IAM invoker)        (IAM login)    (private, HA)   │
 │ State bucket (CMEK)        │  └──────────────────────────────────────────────────────┘
 │ Service accounts           │          ▲ pull images             ▲ write samples
 │ Data Access audit logs     │  ┌─ training ─────────────┐  ┌─ serving ───────────────────────────┐
 └────────────────────────────┘  │ GKE, private, DNS      │  │ GKE, private, DNS endpoint          │
                                 │ endpoint only          │  │ general · runners (tainted) · gpu   │
                                 │ system · gpu (0 → N)   │  │ Argo CD ─► churn-staging            │
                                 │ ARC: ml-training ◄─────┼──┤            churn-production         │
                                 │  (ephemeral, GPU)      │  │ ARC: ml-deploy (get InferenceSvc)   │
                                 └────────────────────────┘  └─────────────────────────────────────┘
```

| Root | Project | Applied by | When |
|---|---|---|---|
| [`bootstrap`](./bootstrap) | security (+ IAM in all four) | An administrator | Once, and for any change to identities, keys or gates (§6.1) |
| [`ml/platform`](./ml/platform) | ml | `tf-apply-ml` in `infra-ml` | `production.yml`: ticket, freeze check, change approver |
| [`ml/github`](./ml/github) | — (ML repository and organisation) | `tf-apply-ml` + writer App | `production.yml` |
| [`training/cluster`](./training/cluster) | training | `tf-apply-training` in `infra-training` | On merge to `main` (`terraform.yml`) |
| [`training/runners`](./training/runners) | training (in-cluster) | `tf-apply-training` | On merge, after the cluster |
| [`serving/cluster`](./serving/cluster) | serving | `tf-apply-serving` in `infra-serving` | `production.yml` |
| [`serving/platform`](./serving/platform) | serving (in-cluster) | `tf-apply-serving` | `production.yml`, after the cluster |

Each root has its own state under its own prefix of one state bucket. An apply identity can write only its scope's prefixes (§3.1).

---

## 3. Resource walkthrough

### 3.1 `bootstrap`: identities, keys, state and the gates

Applied by an administrator with a local backend first, then migrated into the bucket it creates (§6.1). Nothing in CI can change it: the identities it creates are not allowed to modify themselves.

- **Projects and APIs.** `services.tf` enables each project's APIs, and `agents.tf` creates the service agents that need a key grant before first use (Artifact Registry, Cloud SQL, Secret Manager). GKE and Compute agents are computed from their documented addresses rather than created.
- **Cloud KMS** (`kms.tf`): one key ring, `mlops`, in the region, with five keys:

  | Key | Encrypts |
  |---|---|
  | `tfstate` | The state bucket |
  | `ml-artifacts` | The registry and the three buckets |
  | `ml-database` | Cloud SQL |
  | `training`, `serving` | Each cluster's etcd secrets, boot disks and its Secret Manager secrets |

  - Keys rotate every 90 days and are destroyed only after 30 days scheduled.
  - They carry `prevent_destroy`, and the provider's `deletion_policy = "PREVENT"`.
  - `encrypterDecrypter` goes to Google's **service agents** only. No person and no CI identity can decrypt with them.
- **State** (`state.tf`): created by Terraform with its key from the first apply, versioned, uniform access, public access prevention enforced, and `prevent_destroy`.
- **Workload Identity Federation** (`main.tf`): one pool, one GitHub provider. Its attribute condition pins the immutable **owner and repository IDs** of the infrastructure and ML repositories, so a renamed or re-created repository is not trusted.
- **Identities** (`identities.tf`). Each is bound to an exact subject (`principal://…/subject/<sub>`), never to a whole repository:

  | Identity | Bound to | Can |
  |---|---|---|
  | `tf-plan` | Infrastructure repository, any ref | `viewer` and `iam.securityReviewer` on the four projects, `container.viewer` on the two cluster projects, read the state, and read Helm release records in one namespace (§3.5) |
  | `tf-apply-ml` | Environment `infra-ml` | Artifact Registry, Cloud SQL, network, Cloud Run, Service Networking and Storage admin, **in `ml` only**; act as `mlflow-server` |
  | `tf-apply-training`, `tf-apply-serving` | Environment `infra-<scope>` | `container.admin`, network and Secret Manager admin **in their project only**; act as their cluster's node account |
  | State, per apply identity | — | Write only objects under `<scope>/` (IAM condition), read the rest |
  | `ml-reader` | ML repository, any ref | Read data, invoke MLflow, read inference samples |
  | `ml-trainer`, `ml-builder` | ML repository, `refs/heads/main` only | Train (add data, write MLflow) / push images |
  | `mlflow-server` | Cloud Run | `cloudsql.client` and `cloudsql.instanceUser` |
  | `gke-nodes-<cluster>` | Node pools | `container.defaultNodeServiceAccount`, never the default Compute account |

  No apply identity holds a role that administers **project** IAM or creates service accounts. The resource-level grants they make (a bucket, a repository, a secret, the MLflow service) are listed and tested in their roots.
- **Audit** (`audit.tf`): Data Access logs (`ADMIN_READ`, `DATA_READ`, `DATA_WRITE`) for Cloud Storage and Cloud KMS in `security`, Cloud Storage in `ml`, and Secret Manager in both cluster projects. Who read the state, a model or a runner key is on record.
- **GitHub** (`github.tf`): the infrastructure repository's own gates.
  - **Environments:** `infra-<scope>` accept `main` only. `infra-ml` and `infra-serving` also require a change approver with "prevent self-review", and no admin bypass.
  - **Variables** (`GCP_*`, `TF_*`, `ML_REPOSITORY`, `GITOPS_REPOSITORY`) that every workflow reads. `TF_APPLY_SA` is set per environment.
  - **The `main` ruleset:** code owner review, the `terraform-ok` check, and a **merge queue** that builds one entry at a time (§3.7).

### 3.2 Modules

| Module | What it builds | Notable choices |
|---|---|---|
| [`network`](./modules/network) | VPC with no automatic subnets, one subnet, optional Cloud NAT | Private Google Access; flow logs at a 5-second interval, 50 % sampling, all metadata; a priority-65534 **deny-all ingress rule with logging**, so refused traffic is recorded; NAT for this subnet only, errors logged |
| [`gke`](./modules/gke) | A regional GKE Standard cluster and its node pools | No default node pool. Private nodes, and **IP endpoints disabled**: the only way in is the DNS endpoint, where GKE checks IAM first. Dataplane V2 with intranode visibility. Workload Identity. etcd secrets and boot disks under the cluster's key. Secret Manager add-on and secret sync. Anonymous auth limited. No client certificate, no legacy ABAC. Kubelet read-only port off. Shielded nodes with secure boot. GKE metadata server on every pool. Managed Prometheus. A maintenance window. GPU pools use the managed driver and scale from zero. A validation requires an untainted system pool. |
| [`arc`](./modules/arc) | One Actions Runner Controller scale set: controller, namespaces, credentials | See §3.5 |

### 3.3 `ml/platform`

- **Network:** a VPC with no NAT and no route to the internet. Cloud SQL's private range is peered through Service Networking.
- **Artifact Registry:**
  - `models`: Docker, CMEK, **immutable tags**, cleanup policies. The builder writes to it; the serving nodes read it.
  - `ghcr`: a remote repository caching `ghcr.io`, so both clusters pull ARC and MLflow images through a project they trust, pinned by digest.
- **Buckets:** `dvc`, `mlflow` and `inference`, all CMEK, versioned, with 7-day soft delete and public access prevention.
  - DVC is **add-only**: the trainer has `objectViewer` and `objectCreator`, never delete or overwrite.
  - Inference samples expire after 400 days (`inference_sample_retention_days`).
  - Each grant is a separate, tested resource.
- **MLflow:** Cloud Run, 1 to 4 instances (one always warm for the release workflow), Direct VPC egress for private ranges only.
  - Its database is Cloud SQL for PostgreSQL 17, `db-custom-2-7680` by default: regional (HA), private IP only, CMEK, 30 backups with point-in-time recovery, and statement and connection logging.
  - The instance requires **trusted client certificates** and **connectors**. MLflow logs in as its service account through IAM database authentication: there is no password anywhere.
  - Because Cloud Run's built-in Cloud SQL integration cannot pass flags, the Cloud SQL Auth Proxy runs as a **sidecar** (`--private-ip --auto-iam-authn`, health checks on port 9090). MLflow starts only after the proxy is ready.
  - Only `ml-reader` and `ml-trainer` may invoke the service.

### 3.4 `ml/github`

The ML repository's settings, applied with the writer GitHub App:

- **Variables:** the 14 variables of the [pipeline's §5.1](../../../pipelines/mlops/enterprise/README.md#51-variables) under the same names. A test fails if the set changes.
- **Environments:**
  - `staging`;
  - `model-risk-review`: the model risk team, prevent self-review;
  - `production`.

  All three accept `main` only, with no admin bypass.
- **Ruleset on `main`:** code owner review and the pipeline's two required checks.
- **Runner groups** (organisation level, visible to the ML repository only, never to public repositories):

  | Group | Restricted to workflows | Why |
  |---|---|---|
  | `ml-training` | **No** | It runs `reproduce` on pull requests. A pull request run's ref is `refs/pull/<n>/merge`, and GitHub matches selected workflows on a pinned ref (`…/ml-ci.yml@refs/heads/main`), so a restriction would refuse every pull request. Isolation comes from the runner (ephemeral, no cloud identity, restricted Pod) and from `ml-trainer` accepting `main` only. |
  | `ml-deploy` | **Yes:** `ml-release.yml` and `ml-canary.yml` at `refs/heads/main` | Only those two workflows, from `main`, may run where the Kubernetes API is reachable. |

### 3.5 `training/*` and `serving/*`

| Setting | `training/cluster` | `serving/cluster` |
|---|---|---|
| Subnet / Pods / Services | 10.10.0.0/20 · 10.12.0.0/14 · 10.16.0.0/20 | 10.20.0.0/20 · 10.24.0.0/14 · 10.28.0.0/20 |
| Pools (total across zones) | `system` e2-standard-4, 1–2 nodes; `gpu` g2-standard-8 + NVIDIA L4, **0–4**, 200 GB disk, label `workload=training-runner` | `general` e2-standard-8, 3–9 nodes; `runners` e2-standard-4, **0–2**, taint `workload=ci-runner:NoSchedule`; `gpu` 0–2 |
| Egress | Cloud NAT (runners talk to GitHub) | Cloud NAT |

The in-cluster roots (`training/runners`, `serving/platform`) configure their Kubernetes and Helm providers from the cluster's **DNS endpoint** and the caller's Google token. The endpoint presents a certificate from a public CA, so no cluster CA is handled.

- **Release records** (`releases.tf`): Helm stores release state in Secrets. They live in a namespace of their own, `terraform-releases`. A Role there lets `tf-plan` `get` and `list` Secrets, so a pull request can refresh Helm releases **without being able to read any credential** elsewhere in the cluster.
- **Actions Runner Controller** (`modules/arc`, chart 0.15.1):
  - **Credentials:** three Secret Manager secrets (`arc-<name>-app-id`, `-installation-id`, `-private-key`), CMEK, replicated in the region only. Terraform writes the two identifiers; an administrator adds the private key (§6.3).
  - **Sync into the cluster:** a SecretProviderClass and a SecretSync copy the three secrets into the `arc-github-app` Secret. A dedicated Kubernetes service account, `arc-secret-sync`, is the only principal granted `secretAccessor`. ARC reads a Kubernetes Secret only; Google recommends mounted files where the software can use them, which ARC cannot.
  - **Controller:** in `arc-system` (Pod Security `baseline`), watching only `arc-runners`, with a non-root, read-only root filesystem.
  - **Runners:** in `arc-runners` (Pod Security **`restricted`**, ingress denied by a NetworkPolicy), ephemeral, uid 1001, all capabilities dropped, image pinned by digest through the `ghcr` cache.
- **`training/runners`:** scale set `ml-training` with labels `self-hosted, linux, x64, gpu`. Each runner tolerates the GPU taint and selects `workload=training-runner`. It requests 6 CPU and 24 GiB with a 28 GiB limit plus one `nvidia.com/gpu`, so **one job is one node**. Its service account token is **not mounted**.
- **`serving/platform`:**
  - **Namespaces:** `churn-staging` and `churn-production` (Pod Security `baseline` enforced, `restricted` warned and audited), with the service accounts `churn-predictor` and `inference-exporter` (Workload Identity to `objectCreator` on the inference bucket).
  - **Runners:** scale set `ml-deploy` on the tainted `runners` pool. Its service account may only `get` InferenceServices in the two namespaces, which is what `verify-staging` and the canary analysis read.
  - **Argo CD** (chart 10.20.12, v3.6.6): admin account disabled, no Dex, no notifications, `ClusterIP` only. No password exists (§7).
  - **Two Argo CD projects:**
    - `ml`: the GitOps repository only, the two namespaces only, kind `InferenceService` only.
    - `platform`: `platform/serving` of the same repository, cluster-wide, for the add-ons (Knative, KServe, cert-manager, Prometheus operator, the inference exporter).
  - **Applications:** an ApplicationSet generates one Application per `apps/churn/overlays/<env>` (automated prune and self-heal). The `platform` Application never prunes.

### 3.6 `policy/`: rules on every plan

Conftest evaluates [`policy/terraform.rego`](./policy/terraform.rego) on `terraform show -json` of every plan, before it can be uploaded for an apply. Trivy and Checkov read the code; the policy reads the values Google Cloud would receive. 24 tests in [`terraform_test.rego`](./policy/terraform_test.rego).

| Rule | Denies |
|---|---|
| Private clusters | A cluster with an IP endpoint enabled, or without private nodes |
| CMEK | A bucket without a default key; an Artifact Registry repository without `kms_key_name` |
| Public buckets | `public_access_prevention` other than `enforced` |
| Immutable images | A standard Docker repository without immutable tags |
| Private databases | Cloud SQL with a public IPv4 address |
| Open ingress | An `INGRESS` firewall rule that **allows** from `0.0.0.0/0` or `::/0` (the logged deny-all rule passes) |
| IAM | `roles/owner` or `roles/editor` on any `*_iam_member`/`*_iam_binding`; any grant to `allUsers` or `allAuthenticatedUsers` |
| Labels | A labelled resource without `managed-by`, `stack` and `root` (provider `default_labels`, read from `terraform_labels`) |
| Protected types | Deleting or replacing a cluster, key ring, key, Cloud SQL instance, bucket or registry: change the list in a reviewed pull request first |

### 3.7 Workflows

| Workflow | Trigger | Does |
|---|---|---|
| [`terraform.yml`](./.github/workflows/terraform.yml) | Pull request, merge queue, push to `main` | `check` (fmt, validate, tests, TFLint, Trivy, Checkov → code scanning, policy tests, ShellCheck, freeze calendar); `changes` ([`affected-roots.sh`](./scripts/affected-roots.sh)); `plan` of each affected root; `terraform-ok`, the one required check; on `main`, `training-cluster` → `training-runners` |
| [`production.yml`](./.github/workflows/production.yml) | Manual, from `main` | Ticket `CHG` + 7 digits, freeze check; `ml-platform` → `ml-github` → `serving-cluster` → `serving-platform`, each planned, approved in `infra-<scope>`, freeze checked again, then that plan applied |
| [`drift.yml`](./.github/workflows/drift.yml) | Nightly, 04:17 UTC | Plans every root read-only; one `drift` issue, updated or closed |
| [`_root.yml`](./.github/workflows/_root.yml) | Called | Plan with `tf-plan` (`-lock=false`), Conftest, optional apply of the saved plan as `tf-apply-<scope>` |

- **Merge queue.** The `merge_group` event runs the same plan on main plus the pull request. `changes` diffs from the queue's base commit. With one entry built at a time, two changes that each planned cleanly alone are never applied together untested ([GitHub: managing a merge queue](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue)).
- **Audit trail.** The apply sets `GOOGLE_TERRAFORM_USERAGENT_EXTENSION` to `mlops-enterprise-run/<run id> change/<ticket>`. The provider appends it to its user agent ([provider reference](https://registry.terraform.io/providers/hashicorp/google/latest/docs/guides/provider_reference)), and Cloud Audit Logs record it as `callerSuppliedUserAgent` ([AuditLog](https://cloud.google.com/logging/docs/reference/audit/auditlog/rest/Shared.Types/AuditLog)). Google notes the field is **not authenticated**: it links a log entry to a run and ticket; the authenticated principal, `tf-apply-<scope>` delegated from the environment's subject, proves who acted.

---

## 4. Security model

| Threat | Control |
|---|---|
| A pull request rewrites a workflow to apply or to steal a write credential | Apply identities trust `environment:infra-<scope>` subjects only; environments accept `main` only; production scopes need a change approver. The writer App's key is an `infra-ml` environment secret. Pull requests can reach `tf-plan` and the read-only App, nothing more. |
| A pull request reads secrets through Helm | `tf-plan` has `container.viewer`, which has no Secrets permission, plus `get`/`list` on Secrets in `terraform-releases` only, which holds release records and nothing else |
| CI grants itself more access | Identities and project IAM exist only in `bootstrap`, applied by an administrator. Apply identities cannot change project IAM or create service accounts. |
| A pull request trains with production credentials | `ml-trainer` and `ml-builder` accept `refs/heads/main` only. Pull requests get `ml-reader`. Training runners have no cloud identity and no Kubernetes token. |
| A runner is compromised | Ephemeral (one job per Pod), `restricted` Pod Security, no inbound traffic, no service account token (training), a tainted node pool away from models (serving), GKE metadata server instead of the node's identity |
| A runner key leaks | One GitHub App per cluster: a key from one cluster registers no runner in the other's group. Keys live in Secret Manager under CMEK, readable by one Kubernetes service account, with Data Access logs. |
| Someone deploys a model by hand | Argo CD's `ml` project accepts InferenceServices from the GitOps repository only. Argo CD has no password. The deploy runners can only `get`. |
| The control plane is reached from the internet | IP endpoints are disabled. The DNS endpoint authorises every request with IAM before Kubernetes sees it, and `system:anonymous` is limited. |
| Data at rest is read outside Google's controls | CMEK on state, buckets, registry, database, cluster secrets, boot disks and Secret Manager. Only service agents may use the keys. |
| A routine change destroys something stateful | `prevent_destroy` and deletion protection in code; the policy refuses deleting protected types in any plan |
| Infrastructure changes outside Terraform | Nightly drift plan and a tracked issue |

**Accepted, documented gaps:**
- **MLflow invoker.** Cloud Run IAM is all-or-nothing, so `ml-reader` could also write to MLflow ([pipeline §4](../../../pipelines/mlops/enterprise/README.md#4-security-model)).
- **MLflow database role.** MLflow's database user has `cloudsqlsuperuser`, the only role the API can assign (§8).

---

## 5. Repository contract

| Item | Expectation |
|---|---|
| Repository | Its own, e.g. `ml-infrastructure`, in the same organisation as the ML and GitOps repositories (bootstrap validates the owner) |
| Layout | This directory at the repository root. `affected-roots.sh` also works from a subdirectory. |
| `terraform.tfvars` | Committed in `ml/github`, `training/runners` and `serving/platform`: App and team IDs, reviewed like code. Everything shared comes from repository variables. Bootstrap's settings stay local (`.gitignore`). |
| [`change-freezes.tsv`](./change-freezes.tsv) | `start<TAB>end<TAB>reason`, UTC, end exclusive. A malformed line fails every run. |
| [`.github/CODEOWNERS`](./.github/CODEOWNERS) | Platform team everywhere; security team on `bootstrap/`, `policy/`, `.github/`, `scripts/` and `modules/arc/`; change approvers on `ml/`, `serving/` and the freeze calendar. Replace `ORG`. |
| Names the pipeline depends on | Runner groups `ml-training` and `ml-deploy`; namespaces `churn-staging`, `churn-production` and `arc-runners`; service account `runner`; GitOps paths `apps/churn/overlays/<env>` and `platform/serving` |

### 5.1 Variables (infrastructure repository)

| Name | Where | Set by |
|---|---|---|
| `GCP_REGION`, `GCP_WIF_PROVIDER`, `GCP_PROJECTS`, `TF_STATE_BUCKET`, `TF_PLAN_SA`, `ML_REPOSITORY`, `GITOPS_REPOSITORY`, `CHANGE_APPROVERS`, `OIDC_SUBJECT_FORMAT` | Repository | `bootstrap` |
| `TF_APPLY_SA` | Each `infra-<scope>` environment | `bootstrap` |
| `GH_PLAN_APP_CLIENT_ID`, `GH_APPLY_APP_CLIENT_ID` | Repository | You (§6.2) |
| Secret `GH_PLAN_APP_KEY` | Repository | You |
| Secret `GH_APPLY_APP_KEY` | `infra-ml` environment only | You |

---

## 6. One-time setup

### Values to replace

The values committed in this example are not yours. Each one ends with an `# EXAMPLE` comment, and `.github/CODEOWNERS` names the placeholder organisation `@ORG`. Replace the value, then delete the comment. Until every one is gone, the apply job stops at its first step, **No example values left**, before it asks for any credential, and prints the lines that remain.

| File | Values | Where to find yours |
|---|---|---|
| `.github/CODEOWNERS` | `@ORG` and the team names | Your organisation's login, and its team slugs: `gh api orgs/<org>/teams --jq '.[].slug'` |
| `ml/github/terraform.tfvars` | `gitops_app_client_id`; `model_risk_reviewers.teams` | §6.4: `gh api apps/<app-slug> --jq .client_id`; `gh api orgs/<org>/teams/<team-slug> --jq .id` |
| `training/runners/terraform.tfvars`, `serving/platform/terraform.tfvars` | `runner_app`: `id`, `installation_id`, a different App for each cluster | §6.3: `gh api apps/<app-slug> --jq .id`; the installation ID is the number at the end of the installation's settings page address |
| `bootstrap/terraform.tfvars` (copied from `bootstrap/terraform.tfvars.example`, §6.1) | The bootstrap inputs | §6.1. An administrator applies bootstrap by hand, so the apply job's check does not cover this file: review it before `terraform apply`. |


### 6.1 Projects and bootstrap (an administrator)

1. **Projects.** Create four projects with billing (`security`, `ml`, `training`, `serving`) and a state bucket name.
2. **Settings.** Copy [`bootstrap/terraform.tfvars.example`](./bootstrap/terraform.tfvars.example) to `terraform.tfvars`. Fill in:
   - both repositories with their owner and repository **IDs**: `gh api repos/<owner>/<repo> --jq '{owner_id: .owner.id, id: .id}'`;
   - the GitOps repository name;
   - the change approvers' team or user IDs;
   - the KMS protection level (`SOFTWARE` or `HSM`).
3. **First apply, local state.** The bucket that will hold the state does not exist yet. Create `bootstrap/backend_override.tf` (ignored by Git):

   ```hcl
   terraform {
     backend "local" {}
   }
   ```

   ```bash
   terraform -chdir=bootstrap init
   ```

   ```bash
   terraform -chdir=bootstrap apply
   ```

4. **Move the state into the bucket.** Delete `backend_override.tf`, then:

   ```bash
   terraform -chdir=bootstrap init -migrate-state -backend-config="bucket=<state bucket>"
   ```

   Delete the local `terraform.tfstate*` files once the migration has succeeded.

The GitHub provider in bootstrap needs a token with administration rights on the infrastructure repository: an administrator's, for this run only.

### 6.2 GitHub Apps for Terraform

| App | Permissions | Installed on | Credentials go to |
|---|---|---|---|
| `ml-infra-reader` | Repository: Administration, Environments, Variables **read**; Organisation: Self-hosted runners **read**; Metadata read | The ML repository | Client ID → variable `GH_PLAN_APP_CLIENT_ID`; key → **repository** secret `GH_PLAN_APP_KEY` |
| `ml-infra-writer` | The same, **read and write** | The ML repository | Client ID → variable `GH_APPLY_APP_CLIENT_ID`; key → secret `GH_APPLY_APP_KEY` on the **`infra-ml` environment only** |

The organisation permission is what `ml/github` needs to manage runner groups. The installation token carries it whichever repositories it is narrowed to.

### 6.3 Runner controller Apps and their keys

Create **two** GitHub Apps, one per cluster. Each has the organisation permission Self-hosted runners **read and write** and is installed on the organisation. Put their IDs in [`training/runners/terraform.tfvars`](./training/runners/terraform.tfvars) and [`serving/platform/terraform.tfvars`](./serving/platform/terraform.tfvars).

After the root's first apply has created the secrets, add each App's private key as a version of its secret (the root's `private_key_secret` output):

```bash
gcloud secrets versions add arc-ml-training-private-key --project <training project> --data-file ml-training-app.pem
```

```bash
gcloud secrets versions add arc-ml-deploy-private-key --project <serving project> --data-file ml-deploy-app.pem
```

Then delete the downloaded `.pem` files. The key reaches the cluster within the secret sync rotation interval (120 s). The controller registers the scale set once it can read it.

### 6.4 GitOps access

- **The pipeline's writer App.** Create an App with Contents **read and write** on the GitOps repository only.
  - Put its client ID in [`ml/github/terraform.tfvars`](./ml/github/terraform.tfvars); it becomes the ML repository's `GITOPS_APP_CLIENT_ID`.
  - Add its private key as the secret `GITOPS_APP_PRIVATE_KEY` on the ML repository's `staging` and `production` environments, by hand: the only jobs that commit to the GitOps repository run there. Terraform never sees it.
- **Argo CD's reader.** Create an App with Contents **read** on the GitOps repository. Create its repository credential in the `argocd` namespace (the `argocd_namespace` output), through the DNS endpoint ([Argo CD: declarative setup](https://github.com/argoproj/argo-cd/blob/v3.6.6/docs/operator-manual/declarative-setup.md)):

  ```bash
  gcloud container clusters get-credentials serving --region <region> --project <serving project> --dns-endpoint
  ```

  ```bash
  kubectl -n argocd create secret generic gitops-repository \
    --from-literal=type=git \
    --from-literal=url=https://github.com/<org>/<gitops-repository>.git \
    --from-literal=githubAppID=<app id> \
    --from-literal=githubAppInstallationID=<installation id> \
    --from-file=githubAppPrivateKey=argocd-reader.pem
  ```

  ```bash
  kubectl -n argocd label secret gitops-repository argocd.argoproj.io/secret-type=repository
  ```

### 6.5 Platform add-ons, through GitOps

Argo CD's `platform` Application syncs `platform/serving` of the GitOps repository. Put there what the pipeline expects on the serving cluster:
- Knative Serving, KServe in Serverless mode, and cert-manager;
- the Prometheus operator, with a Prometheus at `prometheus-operated.monitoring.svc:9090` (the pipeline's `PROMETHEUS_URL`);
- the request-log exporter, running as `inference-exporter` in `churn-production` and writing `<YYYY-MM-DD>.csv` to the inference bucket.

They are not Terraform here: the platform team reviews and upgrades them in the GitOps repository, and Argo CD self-heals them.

### 6.6 First apply, in order

The in-cluster roots (`training/runners`, `serving/platform`) read their cluster even to plan. Before the cluster exists, a pull request that touches one of them fails its plan, and `terraform-ok` with it. So each cluster is applied first, and the in-cluster root's App IDs follow in a pull request:

1. `bootstrap` (§6.1).
2. Run `terraform.yml` manually on `main`: it applies `training/cluster`. `training/runners` stops at **No example values left**, as intended.
3. A pull request with `training/runners/terraform.tfvars` (§6.3). On merge, `training/runners` is applied. Add the training key (§6.3).
4. A pull request with `ml/github/terraform.tfvars` (§6.4), then `production.yml` with roots `ml-and-serving`: it applies `ml/platform`, `ml/github` and `serving/cluster`, and `serving/platform` stops at **No example values left**.
5. A pull request with `serving/platform/terraform.tfvars` (§6.3), then `production.yml` with roots `serving`. Add the serving key (§6.3), the GitOps secrets (§6.4) and the add-ons (§6.5).
6. In the ML repository, run the pipeline's first data import ([pipeline §6](../../../pipelines/mlops/enterprise/README.md#6-one-time-setup)).

---

## 7. Operating it

| Task | How |
|---|---|
| Change the training cluster or its runners | Pull request; it is applied on merge |
| Change the ML project, the ML repository's settings or serving | Pull request, merge, then `production.yml` with a ticket; a change approver reviews the plan in the run summary |
| Emergency production change | `production.yml` with `emergency: true`: skips the freeze, never the approval |
| Use Argo CD | `gcloud container clusters get-credentials serving --dns-endpoint …`, then `argocd --core app list`: the CLI talks to the Kubernetes API, so IAM and RBAC decide |
| Rotate a runner App key | Generate a new key in GitHub, `gcloud secrets versions add …`, wait for the sync, then delete the old key in GitHub and disable the old version |
| Upgrade ARC, Argo CD, MLflow or the proxy | Change chart version, or image tag **and** digest, in the root's variables. The plan shows the Helm diff. |
| Add a GPU type | `gpu` in the cluster root's variables; check the region's zones offer it |
| Freeze changes | Add a line to `change-freezes.tsv` (code owners: change approvers) |
| Drift issue opened | Either revert the manual change, or codify it in a pull request; for `ml`/`serving`, a merged but unapplied change shows here until `production.yml` runs |

---

## 8. Design decisions and trade-offs

| Decision | Instead of | Why |
|---|---|---|
| Four projects, one per trust boundary | One project per environment | Training runs untrusted pull-request code on GPUs and must never share a project, network or node identity with serving. Keys and identities belong to neither. |
| Staging and production share the serving cluster, in two namespaces | A cluster per environment | The pipeline has one `ml-deploy` group that reads both namespaces. The way out is a second cluster and a second scale set, the same modules applied twice. |
| Training applied on merge, `ml` and `serving` by `production.yml` | Everything on merge | Training is the pipeline's CI; the registry, MLflow and serving cluster are production and change-controlled |
| Merge queue, one entry built at a time | Strict "up to date" branches | It tests the merged result without asking authors to rebase; throughput is lower, which suits infrastructure |
| GitHub-hosted runners for Terraform, the DNS endpoint for clusters | A runner inside each VPC | GKE checks IAM before Kubernetes; no runner, peering or bastion to maintain |
| Actions Runner Controller installed by Terraform | Argo CD, like the other add-ons ([design §6.7](../../../../docs/catalog/iac-design.md#67-clusters-in-terraform-workloads-in-gitops)) | The training cluster runs pull-request code and has no GitOps agent, which would put a Git credential there. The scale set is the contract with `ml/github`'s runner groups, and its credentials span Google IAM and Kubernetes: one reviewed change ([design §6.9](../../../../docs/catalog/iac-design.md#69-mlops--enterprise-gpu-runners-and-gitops-serving-on-private-gke)) |
| Helm release records in their own namespace | Default namespace, or `container.admin` for plans | A plan can refresh Helm releases without being able to read any credential |
| Argo CD with no password, `argocd --core` | SSO or the admin account | No credential to rotate or leak; IAM and Kubernetes RBAC already identify people |
| Argo CD, ApplicationSet and projects via the `argocd-apps` chart | `kubernetes_manifest` | Argo CD's CRDs do not exist at plan time on a new cluster, and `kubernetes_manifest` needs them to plan |
| Argo CD images from `quay.io` through NAT, pinned by chart version | The `ghcr` cache, pinned by digest | The chart's images are on quay.io; ARC and MLflow images, which run CI and hold credentials, are pinned by digest |
| Secret sync into a Kubernetes Secret | Mounting files with the CSI driver | ARC reads a Kubernetes Secret only. Google recommends files where software supports them. |
| `cloudsqlsuperuser` for MLflow's database user | A narrow role | It is the only role the Cloud SQL API can assign. A narrower grant needs SQL run inside the database. The instance holds MLflow's data only. |
| `ml-training` not restricted to workflows | Restricted, as the pipeline README first said | GitHub matches pinned refs, and pull requests run on `refs/pull/<n>/merge`; §3.4 |
| `roles/viewer` for `tf-plan` | A custom read role | It reads every resource type the roots manage, and none of them stores data that `viewer` reveals (object data, secret payloads and database contents need other roles). The policy forbids `owner` and `editor`. |

---

## 9. Beyond this tier

- **Binary Authorization** with attestations from the pipeline's signed release bundle, instead of digest pinning alone.
- **VPC Service Controls** around `ml` and `security`, so stolen tokens cannot read data from outside the perimeter. This is the network-level control for the DNS endpoint.
- **Organisation policies** enforcing CMEK and restricting resource locations, rather than this stack's policy checks.
- **FQDN network policies** limiting what runners can reach.
- A **GitOps repository as code** (its ruleset and Argo CD's App), which the DevOps · Enterprise stack shows.

---

## 10. Validation and known limitations

| Check | Result |
|---|---|
| `terraform fmt -check -recursive` | Clean |
| `terraform validate` (7 roots, 3 modules; google and google-beta 8.12.0, github 6.13.0, helm 3.3.0, kubernetes 3.6.0; Terraform 1.17.3) | Valid |
| TFLint 0.66 (preset `all`, Google ruleset 0.41.0) | No issues |
| Trivy 0.77 `config`, with the workflow's `TF_VAR_*` (`scripts/lint-iac-vars/`) | No findings. Accepted inline with reasons: GCP-0061 (authorized networks; IP endpoints disabled), GCP-0074 (Trivy reads the deny-all rule as an open allow), and GCP-0077 on the `ml` buckets (Data Access audit logs in place of usage logs, as Google recommends) |
| Checkov 3.4.15 | 162 passed, 0 failed, 14 skipped (eight checks, counted per resource), each inline with its reason: CKV_GCP_12, 20, 65, 66 and 69 on the cluster (Dataplane V2 network policy, authorized networks with no IP endpoint, no Google Groups RBAC, Binary Authorization in §9, metadata server set per pool); CKV_GCP_62 on the four buckets (Cloud Audit Logs, `bootstrap/audit.tf`); CKV_GCP_79 (PostgreSQL 17 on purpose); CKV_GCP_125 (exact subjects per identity instead of one in the pool condition) |
| `terraform test` | 51 passed: bootstrap 17, `network` 4, `gke` 6, `arc` 6, `ml/platform` 5, `ml/github` 4, `training/cluster` 2, `training/runners` 2, `serving/cluster` 1, `serving/platform` 4 |
| Conftest | `fmt` clean, 24 policy tests passed |
| actionlint, ShellCheck, zizmor | Clean; two accepted inline (`github-app`: the App's installation permissions are the control) |
| `affected-roots.sh` | Exercised on a scratch repository: `modules/gke` selects both clusters, `modules/network` the three network roots, `modules/arc` both runner roots, `policy/` every root, `bootstrap/` and `README.md` none |

**Mutation tests.** Eleven deliberate regressions were run against the tests. The first pass caught ten. The miss, relaxing Cloud SQL to `ENCRYPTED_ONLY`, led to a new assertion, and all eleven now fail their intended test:
- enabling the IP endpoint;
- `baseline` instead of `restricted` for runners;
- mounting the runner token always;
- binding the apply identity to `main` instead of its environment;
- dropping `DATA_READ` audit logs;
- unrestricting `ml-deploy`;
- `ENCRYPTED_ONLY` on the database;
- `objectAdmin` for the trainer on DVC;
- letting the `ml` Argo CD project create any kind;
- `list`/`watch` for deploy runners;
- `watch` for the plan identity on release records.

**Not validated, and what to watch for on a first apply:**
- Mock providers do not evaluate IAM, conditions or RBAC. Check the state-prefix conditions with Policy Troubleshooter, and the runner Roles with `kubectl auth can-i --as`.
- The policy rules were tested on synthetic plans, not on a real plan of these roots. Run `conftest test` on each first real plan and read what it reports.
- **No default node pool:** creating the cluster without one requires GKE 1.36.4-gke.1469000 or later. The module pins `min_master_version = "1.36"`; check what the region's release channel offers.
- **Secret sync** needs GKE 1.33 or later, and the secret's versions must be in the cluster's region, which `user_managed` replication guarantees.
- ARC on GKE with a `restricted` namespace is the chart's documented security context. A runner image that needs root (Docker-in-Docker) would not run, by design.

---

## 11. Files

```
bootstrap/            identities, keys, state, audit logs, this repository's gates (admin-applied)
modules/network/      VPC, subnet, logged deny-all ingress, optional NAT
modules/gke/          private regional cluster and node pools
modules/arc/          one runner scale set: controller, namespaces, Secret Manager → Secret
ml/platform/          registry, buckets, MLflow on Cloud Run, Cloud SQL
ml/github/            the ML repository's variables, environments, ruleset, runner groups
training/cluster/     training GKE cluster (GPU pool from zero)
training/runners/     ml-training scale set
serving/cluster/      serving GKE cluster
serving/platform/     namespaces, ml-deploy scale set, Argo CD and its projects
policy/               Conftest rules on every plan, with tests
scripts/              affected-roots.sh, check-change-window.sh
change-freezes.tsv    production freeze calendar
.github/workflows/    terraform.yml, production.yml, drift.yml, _root.yml
```

**Sources**:
- Google Cloud:
  - [GKE network isolation and the DNS-based endpoint](https://cloud.google.com/kubernetes-engine/docs/concepts/network-isolation)
  - [GKE Secret Manager add-on](https://cloud.google.com/kubernetes-engine/docs/how-to/secret-manager)
  - [Sync secrets to Kubernetes Secrets](https://cloud.google.com/kubernetes-engine/docs/how-to/sync-secrets)
  - [Workload Identity Federation for GKE](https://cloud.google.com/kubernetes-engine/docs/concepts/workload-identity)
  - [Encrypting Secrets at the application layer](https://cloud.google.com/kubernetes-engine/docs/how-to/encrypting-secrets)
  - [CMEK for GKE](https://cloud.google.com/kubernetes-engine/docs/how-to/using-cmek)
  - [GPUs on GKE](https://cloud.google.com/kubernetes-engine/docs/how-to/gpus)
  - [Workload Identity Federation with deployment pipelines](https://cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines)
  - [Cloud SQL Auth Proxy](https://cloud.google.com/sql/docs/postgres/sql-proxy)
  - [IAM database authentication](https://cloud.google.com/sql/docs/postgres/add-manage-iam-users)
  - [Cloud SQL CMEK](https://cloud.google.com/sql/docs/postgres/cmek)
  - [Cloud Run Direct VPC egress](https://cloud.google.com/run/docs/configuring/vpc-direct-vpc)
  - [Artifact Registry CMEK](https://cloud.google.com/artifact-registry/docs/cmek)
  - [AuditLog reference](https://cloud.google.com/logging/docs/reference/audit/auditlog/rest/Shared.Types/AuditLog)
- GitHub:
  - [Managing access to self-hosted runners](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/manage-access)
  - [Managing a merge queue](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue)
  - [Actions Runner Controller](https://github.com/actions/actions-runner-controller)
- Argo CD: [declarative setup](https://github.com/argoproj/argo-cd/blob/v3.6.6/docs/operator-manual/declarative-setup.md)
- Terraform: [Google provider reference](https://registry.terraform.io/providers/hashicorp/google/latest/docs/guides/provider_reference)
