import { IDENTITY } from "./identity";
import type { SiteContent } from "./types";

const REPO_URL = IDENTITY.repo;
const PIPELINE_SRC = `${REPO_URL}/tree/main/catalog/pipelines/devsecops/enterprise`;

export const en: SiteContent = {
  locale: "en",
  profile: {
    name: "Jean Fortin-Moreau",
    title: "Senior DevOps Engineer · DevSecOps · Platform · Full-Stack",
    tagline:
      "13+ years in IT. I build the platform, the pipeline that secures it, and the application code that runs on it.",
    location: "Québec, Canada · Bilingual French / English",
    availableFrom: "2027-01-05",
    summary: [
      "Senior DevOps Engineer with 13+ years in IT, including 10+ years of software development and 4+ years in Senior and Principal DevOps roles. Specialized in Kubernetes, containerized microservices, Infrastructure as Code (Terraform, SaltStack, Helm) and CI/CD pipelines (Azure DevOps, GitHub Actions, Bitbucket, Drone).",
      "A full-stack background in Node.js, TypeScript, C#, Java and Python means I work on both sides of the line: refactoring microservices for Kubernetes, tuning performance, troubleshooting production, reviewing code for development teams and documenting the infrastructure they depend on.",
    ],
    highlights: [
      {
        label: "Platform & security",
        text: "Prepared infrastructure libraries and applications for a Kubernetes transition, hardened clusters with a baseline zero-trust implementation, and operated Istio as a service mesh. Set up OpenID Connect on MinIO and HashiCorp Vault, and SAML SSO on Azure.",
      },
      {
        label: "Cloud & distributed systems",
        text: "7 years on Microsoft Azure and 3 on AWS, plus production work on GCP. Deployed and operated stateful and event-driven services on Kubernetes: Kafka, Redis, RabbitMQ, MongoDB, PostgreSQL, Elasticsearch, NFS volumes, network rules and certificates.",
      },
      {
        label: "Engineering depth",
        text: "Hands-on across application code and the infrastructure it runs on, with observability through Prometheus, Grafana and Loki.",
      },
    ],
    coreStack: [
      "Kubernetes",
      "Docker",
      "Helm",
      "Terraform",
      "GitHub Actions",
      "Azure DevOps",
      "TypeScript",
      "Node.js",
      "React",
      "Kafka",
      "Redis",
      "HashiCorp Vault",
      "Azure · AWS · GCP",
      "Prometheus · Grafana · Loki",
    ],
  },

  experience: {
    intro:
      "Senior and Principal DevOps roles since 2021, preceded by a decade of software development and systems work.",
    roles: [
      {
        id: "telus",
        title: "Senior DevOps Engineer",
        company: "Focus By Telus",
        location: "Québec",
        start: "2023-04",
        end: "2026-06",
        team: "Infrastructure Team",
        bullets: [
          "Adapted backends, shared libraries and Node.js applications (JavaScript & TypeScript) into Kubernetes-compatible microservices.",
          "Developed and maintained services, backends and libraries across many Node.js applications; fixed bugs and delivered new features (TypeScript).",
          "Built a CLI / TUI tool that generates CI pipelines, Kubernetes configuration and manifest files.",
          "Published to Linux servers using Salt; validated setup, configuration, permissions and logs.",
          "Documented infrastructure, IaC, libraries and applications to support the transition towards Kubernetes.",
        ],
        projects: [
          {
            label: "Kubernetes transition",
            text: "Prepared infrastructure libraries and applications for migration to Kubernetes.",
          },
          {
            label: "Cluster hardening",
            text: "Hardened Kubernetes clusters and implemented a baseline zero-trust model.",
          },
          {
            label: "Single sign-on",
            text: "Set up OpenID in MinIO and HashiCorp Vault, and SAML on Azure.",
          },
          {
            label: "IdP performance",
            text: "Added a Redis cache layer in front of database session queries.",
          },
          {
            label: "Infrastructure repository",
            text: "Explored and implemented a Kubernetes infrastructure repository (IaC).",
          },
          {
            label: "Infrastructure explorations",
            text: "Evaluated MinIO, SeaweedFS, Longhorn, Ceph and Vitess (MySQL).",
          },
        ],
        tech: [
          "Kubernetes",
          "Docker",
          "Salt",
          "TypeScript",
          "Node.js",
          "Linux",
          "GitHub",
          "Bitbucket",
          "Drone",
          "Azure",
          "OIDC / SAML / SSO",
          "HashiCorp Vault",
          "MinIO",
          "Prometheus",
          "Grafana",
          "Loki",
          "Redis",
          "Zod",
          "Mocha",
          "Auth0",
          "ACME / Let's Encrypt",
        ],
      },
      {
        id: "ia-principal",
        title: "Principal DevOps Engineer",
        company: "Industrial Alliance",
        location: "Québec",
        start: "2022-07",
        end: "2023-04",
        team: "IT Delivery Centre of Excellence · Agile (Scrum / Kanban)",
        bullets: [
          "Developed the frontend and backend of a self-service web application in Blazor and WebAssembly (SOLID).",
          "Developed the frontend and backend of micro-applications (forms) in React, Angular and ASP.NET MVC.",
          "Worked in a hybrid cloud system in a Microsoft environment (pipelines, automation, CI/CD).",
          "Fixed bugs and delivered features in microservices and functions (C#).",
          "Updated Windows and Linux server images; set up build and deployment agents (Azure DevOps).",
          "Developed and configured pipelines and gates connected to in-house services.",
        ],
        tech: [
          "C#",
          "Blazor",
          "WebAssembly",
          "React",
          "Angular",
          "ASP.NET MVC",
          "Azure DevOps",
          "Windows Server",
          "Linux",
          "PowerShell",
        ],
      },
      {
        id: "bell",
        title: "IoT Senior Software Developer",
        company: "Bell Canada",
        location: "Québec",
        start: "2021-07",
        end: "2022-04",
        bullets: [
          "Analyzed and developed the API, backend and services of a monitoring web application (TypeScript).",
          "Worked in a hybrid cloud system (Docker, Helm, Kubernetes, Terraform, CI/CD).",
          "Implemented proofs of concept and MVPs (CloudEvents, device registry, documentation).",
          "Handled research, analysis, code review, production deployment, support and troubleshooting.",
        ],
        projects: [
          {
            label: "IoT Device Registry — Inventory Sync",
            text: "Event-driven consumption, routing and publication service with data mapping, filtering and field enrichment.",
          },
          {
            label: "Fleet management & analytics",
            text: "Backend, ingestion, persistence and analytics services, the API and their pipelines.",
          },
          {
            label: "Self-service Azure IoT platform (PoC)",
            text: "One-click provisioning of a complete Azure IoT environment, orchestrated through DAGs and defined in Terraform.",
          },
        ],
        tech: [
          "TypeScript",
          "Python",
          "OpenAPI",
          "CloudEvents",
          "Docker",
          "Helm",
          "Kubernetes",
          "Terraform",
          "Mocha",
          "Azure",
        ],
      },
      {
        id: "commetix",
        title: "Senior DevOps Engineer",
        company: "Commetix Systems",
        location: "Winnipeg",
        start: "2021-01",
        end: "2021-06",
        bullets: [
          "Developed the frontend and backend of a microservice web application for cellular sales (React & TypeScript).",
          "Improved DevOps processes (Bash, Travis CI, Kubernetes deployments, IaC, documentation).",
          "Improved system performance: analyzed logs, centralized a redundant service, optimized modules.",
          "Assisted developers with DevOps expertise (walkthroughs, support, code reviews, troubleshooting).",
          "Implemented NFS, a NoSQL database and an event stream service on Kubernetes (MongoDB, Kafka).",
        ],
        projects: [
          {
            label: "Kubernetes services & components",
            text: "NFS, volumes, network rules, TLS certificates, Elasticsearch, MongoDB, Kafka and Istio.",
          },
          {
            label:
              "Microservice platform for mobile sales, repair and assistance",
            text: "Analysis, development and optimization on Kubernetes and GCP.",
          },
        ],
        tech: [
          "Kubernetes (GKE)",
          "Istio",
          "MongoDB",
          "Kafka",
          "Elasticsearch",
          "PostgreSQL",
          "React",
          "TypeScript",
          "Node.js",
          "Travis CI",
        ],
      },
      {
        id: "ia-dev",
        title: "Developer",
        company: "Industrial Alliance",
        location: "Québec",
        start: "2018-10",
        end: "2019-11",
        team: "Accounting and tax sector · Agile (Scrum / Kanban)",
        bullets: [
          "Online invoice PDF form, secured by antivirus scanning and image conversion (Angular, TypeScript, ASP.NET MVC, MySQL).",
          "Online credit card payment form connected to the Moneris API (React, TypeScript).",
          "Features, bug fixes and upgrades in an in-house accounting application.",
          "Database upgrade procedure scripts (MySQL, SQL, Oracle).",
          "Continuous integration across several environment levels (Azure Pipelines, PowerShell).",
        ],
        tech: [
          "Angular",
          "React",
          "TypeScript",
          "ASP.NET MVC",
          "MySQL",
          "Oracle",
          "Azure Pipelines",
          "PowerShell",
        ],
      },
      {
        id: "gartner",
        title: "Associate Developer",
        company: "Gartner",
        location: "Québec",
        start: "2017-03",
        end: "2018-07",
        bullets: [
          "Upgraded a web data extraction platform (PHP).",
          "Created a web extractor management platform (service-oriented architecture, C#).",
          "Created web extraction scripts (JavaScript, WebdriverIO, Selenium, C#).",
          "Created a data extraction processing pipeline (MySQL, RabbitMQ, C#).",
          "Created a UI to consult web checkouts, register sources and schedule runs (AngularJS, Socket.IO, AWS OpsWorks).",
        ],
        tech: [
          "C#",
          "PHP",
          "AngularJS",
          "RabbitMQ",
          "MySQL",
          "Socket.IO",
          "AWS OpsWorks (Chef)",
          "AWS S3",
          "Selenium",
        ],
      },
      {
        id: "freelance",
        title: "Freelance Developer",
        company: "Business Solutions Lab",
        location: "Québec",
        start: "2016-01",
        end: "2020-11",
        bullets: [
          "Freelance work through my own business, alongside salaried roles: designed, analyzed, planned and developed frontend and backend solutions for multiple clients.",
          "Eyewear application connected to a reservation system and a mobile loyalty application (Java, Spring, Angular, Ionic, PostgreSQL).",
          "Mobile application detecting garment type, pattern and colours from a photo (OpenCV, Clarifai, Ionic, Node.js).",
          "Dashboards (Angular, TypeScript, Node.js) and an ERP connector to the Lespac API (PHP).",
        ],
        tech: [
          "Java",
          "Spring",
          "Angular",
          "Ionic",
          "Node.js",
          "PHP",
          "MongoDB",
          "PostgreSQL",
        ],
      },
    ],
    earlier: [
      {
        title: "Junior System Administrator",
        company: "Wanted Technologies",
        location: "Québec",
        period: "2015 – 2016",
      },
      {
        title: "IT Technician (part time)",
        company: "Infospark",
        location: "Berthier-sur-Mer",
        period: "2012 – 2015",
      },
      {
        title: "QA Specialist (intern)",
        company: "Coveo",
        location: "Québec",
        period: "2014",
      },
      {
        title: "IT Technician (intern)",
        company: "Multiver",
        location: "Québec",
        period: "2014",
      },
      {
        title: "Network Administrator (intern)",
        company: "Développement international Desjardins",
        location: "Lévis",
        period: "2013",
      },
    ],
    education: [
      {
        program: "Computer Science — Network Management (work-study)",
        school: "Cégep Limoilou",
        period: "2011 – 2014",
      },
    ],
  },

  skills: {
    intro: "Grouped by the problem they solve.",
    groups: [
      {
        id: "orchestration",
        name: "Containers & orchestration",
        items: [
          "Kubernetes",
          "Docker",
          "Helm",
          "Istio",
          "Stateful workloads",
          "Microservices",
        ],
      },
      {
        id: "iac",
        name: "Infrastructure as Code",
        items: [
          "Terraform",
          "Salt (SaltStack)",
          "Chef (AWS OpsWorks)",
          "Kubernetes infra repos",
          "CLI / TUI generators",
        ],
      },
      {
        id: "cicd",
        name: "CI/CD",
        items: [
          "GitHub Actions",
          "Azure DevOps (pipelines, agents, gates)",
          "Bitbucket",
          "Drone CI",
          "Travis CI",
          "Git",
        ],
      },
      {
        id: "security",
        name: "Security, identity & secrets",
        items: [
          "Cluster hardening",
          "Zero trust (baseline)",
          "HashiCorp Vault",
          "OIDC · OAuth · SAML · SSO",
          "Auth0",
          "IAM",
          "TLS · cert-manager · ACME",
          "SAST · SCA · DAST · secrets & image scanning",
          "Sigstore / cosign · Kyverno",
        ],
      },
      {
        id: "cloud",
        name: "Cloud platforms",
        items: [
          "Microsoft Azure (IoT, App Registrations, IAM)",
          "AWS (S3, OpsWorks)",
          "GCP (GKE)",
          "Hybrid & multi-cloud",
        ],
      },
      {
        id: "observability",
        name: "Monitoring & observability",
        items: [
          "Prometheus",
          "Grafana",
          "Loki",
          "ELK stack",
          "Zabbix",
          "Nagios",
          "Log analysis",
          "Performance tuning",
        ],
      },
      {
        id: "eventing",
        name: "Messaging & event-driven",
        items: [
          "Apache Kafka",
          "RabbitMQ (AMQP)",
          "CloudEvents",
          "Pub / sub",
          "Mapping, filtering & enrichment",
          "Socket.IO",
        ],
      },
      {
        id: "data",
        name: "Data, caching & storage",
        items: [
          "PostgreSQL",
          "MySQL",
          "Oracle",
          "MongoDB",
          "Redis",
          "Elasticsearch",
          "MinIO",
          "NFS",
          "Longhorn",
          "Azure Blob · AWS S3",
        ],
      },
      {
        id: "backend",
        name: "Backend & APIs",
        items: [
          "Node.js",
          "Express",
          "Spring",
          "ASP.NET MVC",
          "REST",
          "OpenAPI",
          "GraphQL",
          "Zod",
        ],
      },
      {
        id: "frontend",
        name: "Frontend & mobile",
        items: [
          "React",
          "Angular",
          "Blazor / WebAssembly",
          "Ionic",
          "TypeScript",
          "HTML5 · CSS / SCSS",
        ],
      },
      {
        id: "languages",
        name: "Languages & scripting",
        items: [
          "TypeScript",
          "JavaScript",
          "C#",
          "Java",
          "Python",
          "PHP",
          "SQL",
          "Bash",
          "PowerShell",
        ],
      },
      {
        id: "practices",
        name: "Architecture & practices",
        items: [
          "Microservices",
          "Event-driven architecture",
          "SOA",
          "DDD",
          "SOLID",
          "Testing (Mocha, Selenium, WebdriverIO)",
          "Code reviews",
          "Agile (Scrum, Kanban)",
          "Technical documentation",
        ],
      },
    ],
  },

  projects: {
    intro:
      "Open-source work you can read line by line, and professional engagements described within what can be shared publicly.",
    items: [
      {
        slug: "devsecops-pipeline",
        title: "Enterprise DevSecOps pipeline for GitHub Actions",
        kind: "open-source",
        context: "Reference implementation",
        period: "2026",
        summary:
          "SAST, SCA, secrets, container image scanning and DAST, gated by one required check, with the scanned image signed and verified at Kubernetes admission.",
        tags: [
          "GitHub Actions",
          "CodeQL",
          "Semgrep",
          "Trivy",
          "Grype",
          "ZAP",
          "cosign",
          "Kyverno",
          "EKS",
        ],
        status:
          "Statically validated (actionlint, shellcheck, scanner dry runs). End-to-end run on hosted runners and a cluster is pending.",
        links: [{ label: "Source & architecture doc", href: PIPELINE_SRC }],
        pipeline: { discipline: "devsecops", tier: "enterprise" },
        body: [
          {
            type: "paragraph",
            text: "A corporate-grade security pipeline built from open-source scanners. Every stage is a reusable workflow; one aggregated check, security-gate, is the only thing branch protection needs to require.",
          },
          { type: "pipeline-diagram" },
          { type: "heading", text: "Design principles" },
          {
            type: "definitions",
            items: [
              {
                label: "Least privilege",
                text: "permissions: {} at every workflow root; each job grants only what it uses. OIDC tokens exist only in publish and DAST. No persisted checkout credentials.",
              },
              {
                label: "Immutable dependencies",
                text: "Every action pinned to a 40-character commit SHA; every downloaded scanner binary verified against its upstream SHA-256 checksum.",
              },
              {
                label: "Scan what you ship",
                text: "The image is built once into an OCI archive, scanned in place, pushed with preserved digests, and the registry digest is asserted equal to the scanned digest.",
              },
              {
                label: "Two engines where misses are expensive",
                text: "CodeQL + Semgrep, Gitleaks + TruffleHog, Trivy + Grype, Dependency Review + OSV-Scanner.",
              },
              {
                label: "Gate on signal, report everything",
                text: "All findings go to Code Scanning as SARIF; gates fire only on high-confidence, actionable classes.",
              },
              {
                label: "Untrusted code gets no credentials",
                text: "Fork and Dependabot PRs run every static gate but never publish or DAST.",
              },
            ],
          },
          { type: "heading", text: "Gate policy" },
          {
            type: "table",
            columns: [
              "Category",
              "Blocks the merge when…",
              "Reported, not blocking",
            ],
            rows: [
              [
                "Secrets",
                "Any Gitleaks finding in range · TruffleHog verified (live) credential",
                "Unverified candidates",
              ],
              [
                "SAST",
                "CodeQL alert at ruleset threshold · new Semgrep ERROR",
                "Warnings, lower-precision results",
              ],
              [
                "SCA",
                "New dependency with advisory ≥ high · denied licence",
                "Existing inventory (OSV)",
              ],
              [
                "Container",
                "Fixable HIGH / CRITICAL in Trivy or Grype · secret in image",
                "Unfixed and lower severities",
              ],
              [
                "DAST",
                "Any High-risk ZAP alert or plan error",
                "Medium alerts (warning)",
              ],
              [
                "Integrity",
                "Digest mismatch · signature or attestation self-verify failure",
                "—",
              ],
            ],
          },
          { type: "heading", text: "Supply-chain integrity" },
          {
            type: "list",
            items: [
              "Keyless cosign signature bound to the publishing workflow's identity: a stolen registry token cannot produce an admissible image.",
              "CycloneDX SBOM and Trivy vulnerability results attached as signed attestations on the image digest.",
              "Kyverno ImageValidatingPolicy verifies signature and both attestations at admission and locks tags to digests.",
              "SHA pinning is not theoretical: in March 2026 most trivy-action tags were force-pushed to credential-stealing commits (GHSA-69fq-xp46-6x23). Tag-pinned pipelines executed them.",
            ],
          },
          { type: "heading", text: "DAST in an ephemeral namespace" },
          {
            type: "paragraph",
            text: "GitHub OIDC assumes an AWS role mapped to a narrowly scoped EKS access entry. Each run creates a namespace with Pod Security restricted, a resource quota and default-deny egress, installs the chart by digest, and reaches it through port-forward so the target is never exposed. ZAP runs an Automation Framework plan; teardown always runs, and a nightly janitor removes orphans.",
          },
          {
            type: "callout",
            tone: "info",
            title: "Honest status",
            text: "Validated statically: actionlint, shellcheck, config parsing, checksum verification, and dry runs of the Gitleaks, TruffleHog, Semgrep, OSV and gate logic. Not yet validated: a full run on GitHub-hosted runners, registry signing, the Kyverno schema on a live cluster, and ZAP exit semantics. Known limitations are documented in the source.",
          },
        ],
      },
      {
        slug: "portfolio-platform",
        title: "This portfolio, as a platform",
        kind: "open-source",
        context: "Personal project",
        period: "2026",
        summary:
          "A prerendered single-page application on GitHub Pages, shipped through the same security discipline as production software.",
        tags: [
          "React Router 8",
          "TypeScript",
          "Vite",
          "GitHub Pages",
          "CSP",
          "CodeQL",
          "Gitleaks",
          "OSV-Scanner",
        ],
        links: [{ label: "Source", href: REPO_URL }],
        body: [
          {
            type: "paragraph",
            text: "The site is a React Router 8 application in framework mode with server rendering disabled at runtime and every route prerendered at build time. Deep links return real HTML with HTTP 200, then hydrate into a client-side SPA.",
          },
          { type: "heading", text: "Architecture decisions" },
          {
            type: "definitions",
            items: [
              {
                label: "Prerender, not a 404 redirect hack",
                text: "The common GitHub Pages SPA trick serves every deep link through 404.html with a 404 status. Prerendering every known route avoids that; 404.html is kept only for genuinely unknown URLs.",
              },
              {
                label: "Content is data, and typed",
                text: "English and French content implement one TypeScript interface, so a missing translation fails the build. Content is loaded by build-time loaders and never shipped as one large bundle.",
              },
              {
                label: "Content Security Policy without a server",
                text: "GitHub Pages cannot set response headers. A build step hashes every inline script and injects a strict CSP meta tag into each prerendered page; a verification script fails CI if any page drifts.",
              },
              {
                label: "Minimal dependency surface",
                text: "No UI framework, no CSS framework, no web fonts, no third-party requests. Fewer packages, fewer advisories, faster pages.",
              },
            ],
          },
          { type: "heading", text: "Delivery pipeline" },
          {
            type: "list",
            items: [
              "Quality gate: Prettier, ESLint, strict TypeScript, Vitest, production build and post-build verification.",
              "Security gate: Gitleaks and TruffleHog, CodeQL (TypeScript and Actions) and Semgrep, Dependency Review and OSV-Scanner — reusable workflows taken from the DevSecOps pipeline project.",
              "Deployment through the official GitHub Pages actions, only from main, only after both gates pass. All actions pinned by commit SHA and kept current by Dependabot.",
            ],
          },
        ],
      },
      {
        slug: "kubernetes-platform-transition",
        title: "Kubernetes transition, hardening & SSO",
        kind: "professional",
        context: "Focus By Telus · Infrastructure Team",
        period: "2023 – 2026",
        summary:
          "Moved Node.js services and shared libraries towards Kubernetes, hardened the clusters with a baseline zero-trust model, and integrated identity across the platform.",
        tags: [
          "Kubernetes",
          "Zero trust",
          "HashiCorp Vault",
          "MinIO",
          "OIDC",
          "SAML",
          "Redis",
          "Salt",
        ],
        links: [],
        body: [
          { type: "heading", text: "Scope" },
          {
            type: "list",
            items: [
              "Adapted backends, shared libraries and Node.js applications into Kubernetes-compatible microservices.",
              "Hardened Kubernetes clusters and implemented a baseline zero-trust model.",
              "Set up OpenID Connect on MinIO and HashiCorp Vault, and SAML single sign-on on Azure.",
              "Added a Redis cache layer in front of database session queries to improve identity-provider performance.",
              "Explored and implemented a Kubernetes infrastructure repository (IaC).",
              "Evaluated storage and database options: MinIO, SeaweedFS, Longhorn, Ceph and Vitess.",
              "Documented infrastructure, IaC, libraries and applications to support the transition.",
            ],
          },
          {
            type: "callout",
            tone: "info",
            title: "About this write-up",
            text: "Employer work: described at the level of detail that can be shared publicly. Happy to go deeper in conversation.",
          },
        ],
      },
      {
        slug: "pipeline-manifest-generator",
        title: "CI pipeline & Kubernetes manifest generator",
        kind: "professional",
        context: "Focus By Telus · Infrastructure Team",
        period: "2023 – 2026",
        summary:
          "A CLI / TUI tool that generates CI pipelines, Kubernetes configuration and manifest files, so services onboard to the platform the same way every time.",
        tags: [
          "CLI / TUI",
          "TypeScript",
          "Node.js",
          "Kubernetes",
          "CI/CD",
          "Developer enablement",
        ],
        links: [],
        body: [
          {
            type: "paragraph",
            text: "Moving many Node.js applications onto Kubernetes means writing many pipeline and manifest files. The generator turns that into a guided, repeatable step instead of hand-written copies.",
          },
          {
            type: "list",
            items: [
              "Generates CI pipeline definitions, Kubernetes configuration and manifest files.",
              "Command-line and terminal-UI (TUI) interfaces.",
              "Part of the platform team's developer-enablement work alongside documentation, walkthroughs and code reviews.",
            ],
          },
        ],
      },
      {
        slug: "azure-iot-self-service",
        title: "Self-service Azure IoT environment platform",
        kind: "professional",
        context: "Bell Canada · IoT",
        period: "2021 – 2022",
        summary:
          "Proof of concept letting solution teams provision a complete Azure IoT environment with one click instead of setting up infrastructure by hand.",
        tags: [
          "Azure IoT",
          "Terraform",
          "Platform as a service",
          "DAG orchestration",
          "Pipelines",
        ],
        links: [],
        body: [
          {
            type: "paragraph",
            text: "Built within a multidisciplinary team. Provisioning was orchestrated through DAGs and model pipelines, with the environment itself defined in Terraform.",
          },
          {
            type: "definitions",
            items: [
              {
                label: "Problem",
                text: "Each solution team set up its Azure IoT infrastructure by hand.",
              },
              {
                label: "Approach",
                text: "Environment templates in Terraform, driven by DAG-orchestrated pipelines.",
              },
              {
                label: "Outcome",
                text: "A working one-click provisioning proof of concept.",
              },
            ],
          },
        ],
      },
      {
        slug: "iot-device-registry-sync",
        title: "IoT Device Registry — Inventory Sync",
        kind: "professional",
        context: "Bell Canada · IoT",
        period: "2021 – 2022",
        summary:
          "An event-driven service that consumes, routes and publishes device inventory events with data mapping, filtering and field enrichment.",
        tags: [
          "Event-driven",
          "CloudEvents",
          "TypeScript",
          "OpenAPI",
          "Kubernetes",
          "Helm",
        ],
        links: [],
        body: [
          {
            type: "list",
            items: [
              "Analyzed, developed and implemented the consumption, routing and publication service.",
              "Data mapping, filtering and field enrichment between inventory sources and the device registry.",
              "Proofs of concept and MVPs around CloudEvents and the device registry, with documentation.",
              "Shipped through Docker, Helm, Kubernetes and Terraform pipelines; production deployment and support.",
            ],
          },
        ],
      },
      {
        slug: "gke-microservice-platform",
        title: "Microservice platform on GKE",
        kind: "professional",
        context: "Commetix Systems",
        period: "2021",
        summary:
          "Sale, repair and assistance platform for mobile devices: application work in React and TypeScript, plus the stateful services and networking underneath on Kubernetes.",
        tags: [
          "GKE",
          "Istio",
          "Kafka",
          "MongoDB",
          "Elasticsearch",
          "NFS",
          "React",
          "TypeScript",
        ],
        links: [],
        body: [
          {
            type: "list",
            items: [
              "Implemented NFS, volumes, network rules, TLS certificates, Elasticsearch, MongoDB, Kafka and Istio on Kubernetes.",
              "Developed frontend and backend services in React, TypeScript and Node.js with PostgreSQL.",
              "Improved performance by analyzing logs, centralizing a redundant service and optimizing modules.",
              "Improved DevOps processes: Bash, Travis CI, Kubernetes deployments, IaC and documentation.",
            ],
          },
        ],
      },
      {
        slug: "ntnrt",
        title: "NTNRT — the FactualReport Engine",
        kind: "open-source",
        context: "Personal project",
        period: "2026",
        summary:
          "Turns a first-person account into a neutral report with fixed rules, and keeps what the narrator saw apart from what others said. Includes a command line, a terminal interface and a job server with an API.",
        cover: {
          file: "ntnrt-tui.webp",
          width: 1600,
          height: 927,
          alt: "The terminal interface lists jobs: queued, done, and one running at 70 percent with its stages",
          frame: "terminal",
        },
        tags: [
          "Python",
          "NLP",
          "spaCy",
          "Redis Streams",
          "REST API",
          "CLI / TUI",
          "systemd",
          "GitHub Actions",
        ],
        status:
          "Pre-alpha (0.15.0). A person must compare every report with the original account.",
        links: [
          {
            label: "Source",
            href: "https://github.com/cyberpunk042/Narrative-to-Neutral-Report-Transformer",
          },
          {
            label: "What works and what does not",
            href: "https://github.com/cyberpunk042/Narrative-to-Neutral-Report-Transformer/blob/main/docs/STATE_OF_NTNRT.md",
          },
        ],
        body: [
          {
            type: "paragraph",
            text: "People often have to describe a difficult event in a form that others will take seriously. NTNRT (Narrative-to-Neutral Report Transformer) rewrites such an account in neutral words. It does not decide what happened: it is a tool for wording, not for truth. For now it reads English only.",
          },
          {
            type: "rewrite",
            columns: ["What was written", "What the report makes of it"],
            rows: [
              {
                written:
                  "Officer Smith grabbed me and shouted that I was resisting.",
                mark: "shouted that I was resisting",
                kind: "Observed event",
                report: "Officer Smith grabbed Reporter.",
              },
              {
                written: "I did not hit him.",
                kind: "Denial, in the writer's own words",
                report: "I did not hit him.",
              },
              {
                written: "The thug tore my jacket for no reason.",
                mark: "thug",
                kind: "Neutral wording",
                report:
                  "The individual tore my jacket -- reporter states no cause was given --",
              },
              {
                written: "Maybe his partner saw it.",
                kind: "Said with a reservation: uncertain",
                report: "Maybe his partner saw it",
              },
            ],
            caption:
              "Real output of NTNRT 0.15.0 for an invented account. That the narrator “was resisting” is what the officer shouted, so it is not listed as an event.",
          },
          { type: "heading", text: "How it works" },
          {
            type: "definitions",
            items: [
              {
                label: "Rules, not a black box",
                text: "31 passes run over a typed intermediate representation, with the policy in YAML. The same text gives the same report, on the operator's own computer. A review by a language model is optional and off by default.",
              },
              {
                label: "Who said it matters",
                text: "If an officer shouts that the narrator resisted, the report does not list “resisted” as an event. Denials stay denials, and the accusations it recognizes are marked as such.",
              },
              {
                label: "Every line has a source",
                text: "Each line of the report names the sentences it comes from, so a reader can compare it with the account.",
              },
              {
                label: "Names can stay out",
                text: "Names, places and numbers can be kept, removed, or replaced by labels and stored separately.",
              },
            ],
          },
          { type: "heading", text: "The job server" },
          {
            type: "flow",
            groups: [
              {
                label: "You",
                parts: [
                  { label: "Browser", text: "the platform, or any web app" },
                  { label: "Terminal", text: "fr, and fr tui" },
                ],
              },
              {
                label: "API",
                parts: [{ label: "fr web", text: "HTTP, published schema" }],
              },
              {
                label: "Queue",
                parts: [
                  { label: "Redis Streams", text: "claims, retries, limits" },
                ],
              },
              {
                label: "Daemon",
                parts: [
                  {
                    label: "Workers",
                    text: "one process each, replaced after a crash",
                  },
                ],
              },
              {
                label: "Engine",
                parts: [
                  {
                    label: "31 passes",
                    text: "rules in YAML, typed representation",
                  },
                ],
                strong: true,
              },
            ],
            caption:
              "From a text to its report. The workers share nothing but the queue and the store.",
          },

          {
            type: "list",
            items: [
              "A daemon takes reports from a Redis Streams queue, with one operating-system process per worker. A crashed worker is replaced, and a job that keeps failing is given up instead of blocking the others.",
              "The command line, the terminal interface and web applications work with the same daemon. Its HTTP API has a published schema.",
              "On four cores, moving from threads to processes and from Python 3.11 to 3.14 raised throughput from 85 to 692 reports a minute, with identical reports.",
              "One command installs it as sandboxed systemd services.",
            ],
          },
          {
            type: "gallery",
            items: [
              {
                picture: {
                  file: "ntnrt-tui.webp",
                  width: 1600,
                  height: 927,
                  alt: "The terminal interface lists jobs: queued, done, and one running at 70 percent with its stages",
                  frame: "terminal",
                },
                caption:
                  "The terminal interface at work: a long account at 70%, with the stage it is in.",
              },
            ],
          },
          {
            type: "bars",
            title: "Reports a minute, four cores",
            items: [
              { label: "Python 3.11, 3 threads", value: 85 },
              { label: "Python 3.11, 4 processes", value: 559 },
              { label: "Python 3.14, 3 processes", value: 692, strong: true },
              { label: "Python 3.14, 4 processes", value: 878 },
            ],
            caption:
              "Measured on one machine with four cores; every setup gave the same reports. The installer keeps one core free, which is the third row.",
          },
          { type: "heading", text: "How it is checked" },
          {
            type: "list",
            items: [
              "More than 3,200 tests, a stress suite, linting and type checks on every change, on Linux and Windows.",
              "CI installs it on a fresh Ubuntu 24.04 server, makes a report, updates it and makes another.",
            ],
          },
          {
            type: "callout",
            tone: "info",
            title: "Honest status",
            text: "It still makes mistakes. In accounts it had not been developed on, 1 to 6 of every 100 event lines were wrong, about 1 act in 3 was missed, and about 1 accusation in 4 passed without a warning. The repository documents how this was measured.",
          },
        ],
      },
      {
        slug: "factualreport-platform",
        title: "FactualReport Platform",
        kind: "open-source",
        context: "Personal project",
        period: "2026",
        summary:
          "The web application on top of NTNRT: a person writes what happened, compares the neutral report with their own words, and decides who may see it. Installed on a self-hosted server with one command.",
        cover: {
          file: "factualreport-home.webp",
          width: 1600,
          height: 1000,
          alt: "The first page: “Write what happened. Get it back in neutral words.” Beside it, an account and what the report says",
          frame: "window",
        },
        tags: [
          "Python",
          "Flask",
          "Cloudflare Tunnel",
          "systemd",
          "Playwright",
          "Privacy",
          "Accessibility",
          "GitHub Actions",
        ],
        status: "Pre-alpha (0.11.0). There is no public site yet.",
        links: [
          {
            label: "Source",
            href: "https://github.com/cyberpunk042/factualreport-platform",
          },
          {
            label: "Tutorial: from an empty server to a site",
            href: "https://github.com/cyberpunk042/factualreport-platform/blob/main/docs/TUTORIAL.md",
          },
        ],
        body: [
          {
            type: "showcase",
            main: {
              file: "factualreport-home.webp",
              width: 1600,
              height: 1000,
              alt: "The first page: “Write what happened. Get it back in neutral words.” Beside it, an account and what the report says",
              frame: "window",
            },
            phone: {
              file: "factualreport-phone.webp",
              width: 640,
              height: 1313,
              alt: "A report on a phone, with what happened and the sentence each line comes from",
              frame: "phone",
            },
            caption:
              "The first page, and a report on a phone. All pictures are the real application with an invented case.",
          },

          {
            type: "paragraph",
            text: "The Engine is made for operators. The platform is made for the person who has something to tell, perhaps on a phone and under stress. It talks to the Engine only through its API, so each can change without the other. For now it is in English only.",
          },
          { type: "heading", text: "Made for the writer" },
          {
            type: "gallery",
            items: [
              {
                picture: {
                  file: "factualreport-report.webp",
                  width: 1600,
                  height: 1000,
                  alt: "A report beside the account it was made from. The line “The heating went out on January 19th, 2024” is chosen, and sentence 3 of the account is marked",
                  frame: "window",
                },
                caption:
                  "The report beside the account: the chosen line and its sentence light up together.",
              },
            ],
          },

          {
            type: "definitions",
            items: [
              {
                label: "The report beside the account",
                text: "Choose a line and see the sentences it comes from, or the other way round. A changed text gives a new version, and versions can be compared.",
              },
              {
                label: "Private until shared",
                text: "Nobody else sees a report until its writer creates an address for it. That address opens one version, with names or with labels, and can be closed again.",
              },
              {
                label: "Leave quickly",
                text: "Every page but the first has a button that opens an everyday page instead. Drafts and lists of reports stay in the browser only if the person agrees.",
              },
              {
                label: "Works without JavaScript",
                text: "Writing, signing in, reading and downloading all work without it. Only drafts and the list of one's own reports need it.",
              },
            ],
          },
          {
            type: "gallery",
            items: [
              {
                picture: {
                  file: "factualreport-write.webp",
                  width: 1600,
                  height: 1000,
                  alt: "The page for writing, with the account in a large field and advice beside it",
                  frame: "window",
                },
                caption:
                  "Writing: a quiet page, with advice for those who do not know where to begin.",
              },
              {
                picture: {
                  file: "factualreport-how.webp",
                  width: 1600,
                  height: 1000,
                  alt: "How the report was made: which words were left out or added",
                  frame: "window",
                },
                caption:
                  "How it was made: every word that the rules left out or added.",
              },
              {
                picture: {
                  file: "factualreport-changes.webp",
                  width: 1600,
                  height: 1000,
                  alt: "Two versions of the account beside each other, with what was removed and added",
                  frame: "window",
                },
                caption: "What changed between two versions of the text.",
              },
              {
                picture: {
                  file: "factualreport-share.webp",
                  width: 1600,
                  height: 1000,
                  alt: "Sharing a report with labels instead of names, or with names",
                  frame: "window",
                },
                caption:
                  "Sharing: with labels or with names, and what to think of first.",
              },
            ],
          },
          { type: "heading", text: "Security and privacy" },
          {
            type: "list",
            items: [
              "Sign-in without passwords: a code by email that works once, for 10 minutes. The answer does not reveal whether an address has reached its limit.",
              "The pages say which companies the text or the address passes through, such as the tunnel and the mail provider.",
              "The address of a report is its key, so it is kept out of the logs, those of the tunnel included.",
            ],
          },
          { type: "heading", text: "Running it" },
          {
            type: "list",
            items: [
              "One installer sets up the Engine and the application, makes a report to prove that they work, and can turn the server into a site behind a Cloudflare Tunnel or nginx.",
              "A self-check tries storage, the daemon, a real report, mail and the site from outside.",
              "Every change is tested in Chromium, Firefox and WebKit, and the installer runs on a fresh Ubuntu 24.04 server.",
              "A one-page report takes less than half a second, and a page of the site 1 to 15 milliseconds.",
            ],
          },
          {
            type: "callout",
            tone: "info",
            title: "Honest status",
            text: "The installation, updates and the tunnel settings are tested in CI. Real use by the public is not: no site is open yet, and sign-in codes by SMS are planned but not built.",
          },
        ],
      },
    ],
  },

  contact: {
    intro:
      "Open to Senior DevOps, DevSecOps and Platform Engineering roles. Email is the fastest way to reach me; a phone number is available on request.",
    languages: "French and English, professionally.",
  },
};
