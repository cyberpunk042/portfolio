import { IDENTITY } from "./identity";
import type { SiteContent } from "./types";

const REPO_URL = IDENTITY.repo;
const PIPELINE_SRC = `${REPO_URL}/tree/main/catalog/pipelines/devsecops/enterprise`;

export const fr: SiteContent = {
  locale: "fr",
  profile: {
    name: "Jean Fortin-Moreau",
    title: "DevOps senior · DevSecOps · Plateforme · Full-Stack",
    tagline:
      "Plus de 13 ans en TI. Je bâtis la plateforme, le pipeline qui la sécurise et le code applicatif qui s'y exécute.",
    location: "Québec, Canada · Bilingue français / anglais",
    availableFrom: "2027-01-05",
    summary: [
      "Ingénieur DevOps senior cumulant plus de 13 ans en TI, dont plus de 10 ans en développement logiciel et plus de 4 ans dans des rôles DevOps senior et principal. Spécialisé en Kubernetes, microservices conteneurisés, infrastructure en tant que code (Terraform, SaltStack, Helm) et pipelines CI/CD (Azure DevOps, GitHub Actions, Bitbucket, Drone).",
      "Mon parcours full-stack en Node.js, TypeScript, C#, Java et Python me permet de travailler des deux côtés : réusiner des microservices pour Kubernetes, optimiser la performance, diagnostiquer la production, faire des revues de code pour les équipes de développement et documenter l'infrastructure dont elles dépendent.",
    ],
    highlights: [
      {
        label: "Plateforme et sécurité",
        text: "Préparation des bibliothèques d'infrastructure et des applications pour une transition vers Kubernetes, durcissement des grappes avec une implémentation zero trust de base et exploitation d'Istio comme maillage de services. Mise en place d'OpenID Connect sur MinIO et HashiCorp Vault, et de l'authentification unique SAML sur Azure.",
      },
      {
        label: "Infonuagique et systèmes distribués",
        text: "7 ans sur Microsoft Azure et 3 sur AWS, en plus de travail en production sur GCP. Déploiement et exploitation de services avec état et événementiels sur Kubernetes : Kafka, Redis, RabbitMQ, MongoDB, PostgreSQL, Elasticsearch, volumes NFS, règles réseau et certificats.",
      },
      {
        label: "Profondeur technique",
        text: "Travail concret autant dans le code applicatif que dans l'infrastructure qui l'exécute, avec l'observabilité assurée par Prometheus, Grafana et Loki.",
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
      "Rôles DevOps senior et principal depuis 2021, précédés d'une décennie de développement logiciel et d'administration de systèmes.",
    roles: [
      {
        id: "telus",
        title: "Ingénieur DevOps senior",
        company: "Focus By Telus",
        location: "Québec",
        start: "2023-04",
        end: "2026-06",
        team: "Équipe Infrastructure",
        bullets: [
          "Adaptation de backends, de bibliothèques partagées et d'applications Node.js (JavaScript et TypeScript) en microservices compatibles avec Kubernetes.",
          "Développement et maintenance de services, de backends et de bibliothèques dans de nombreuses applications Node.js; correction de bogues et livraison de nouvelles fonctionnalités (TypeScript).",
          "Conception d'un outil CLI / TUI qui génère des pipelines CI, de la configuration Kubernetes et des fichiers de manifeste.",
          "Publication sur des serveurs Linux avec Salt; validation de l'installation, des configurations, des permissions et des journaux.",
          "Documentation de l'infrastructure, de l'IaC, des bibliothèques et des applications pour soutenir la transition vers Kubernetes.",
        ],
        projects: [
          {
            label: "Transition vers Kubernetes",
            text: "Préparation des bibliothèques d'infrastructure et des applications pour la migration vers Kubernetes.",
          },
          {
            label: "Durcissement des grappes",
            text: "Durcissement des grappes Kubernetes et implémentation d'un modèle zero trust de base.",
          },
          {
            label: "Authentification unique",
            text: "Mise en place d'OpenID dans MinIO et HashiCorp Vault, et de SAML sur Azure.",
          },
          {
            label: "Performance du fournisseur d'identité",
            text: "Ajout d'une couche de cache Redis devant les requêtes de sessions en base de données.",
          },
          {
            label: "Dépôt d'infrastructure",
            text: "Exploration et implémentation d'un dépôt d'infrastructure Kubernetes (IaC).",
          },
          {
            label: "Explorations d'infrastructure",
            text: "Évaluation de MinIO, SeaweedFS, Longhorn, Ceph et Vitess (MySQL).",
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
        title: "Ingénieur DevOps principal",
        company: "Industrielle Alliance",
        location: "Québec",
        start: "2022-07",
        end: "2023-04",
        team: "Centre d'excellence Livraison TI · Agile (Scrum / Kanban)",
        bullets: [
          "Développement du frontend et du backend d'une application web libre-service en Blazor et WebAssembly (SOLID).",
          "Développement du frontend et du backend de micro-applications (formulaires) en React, Angular et ASP.NET MVC.",
          "Travail dans un système infonuagique hybride en environnement Microsoft (pipelines, automatisation, CI/CD).",
          "Correction de bogues et livraison de fonctionnalités dans des microservices et des fonctions (C#).",
          "Mise à jour d'images de serveurs Windows et Linux; mise en place d'agents de build et de déploiement (Azure DevOps).",
          "Développement et configuration de pipelines et de barrières reliés à des services internes.",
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
        title: "Développeur logiciel senior IdO",
        company: "Bell Canada",
        location: "Québec",
        start: "2021-07",
        end: "2022-04",
        bullets: [
          "Analyse et développement de l'API, du backend et des services d'une application web de surveillance (TypeScript).",
          "Travail dans un système infonuagique hybride (Docker, Helm, Kubernetes, Terraform, CI/CD).",
          "Réalisation de preuves de concept et de PMV (CloudEvents, registre d'appareils, documentation).",
          "Recherche, analyse, revue de code, déploiement en production, soutien et diagnostic.",
        ],
        projects: [
          {
            label: "Registre d'appareils IdO — synchronisation d'inventaire",
            text: "Service événementiel de consommation, de routage et de publication, avec correspondance, filtrage et enrichissement des données.",
          },
          {
            label: "Gestion de flotte et analytique",
            text: "Services de backend, d'ingestion, de persistance et d'analytique, l'API et leurs pipelines.",
          },
          {
            label: "Plateforme libre-service Azure IoT (PdC)",
            text: "Provisionnement en un clic d'un environnement Azure IoT complet, orchestré par des DAG et défini en Terraform.",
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
        title: "Ingénieur DevOps senior",
        company: "Commetix Systems",
        location: "Winnipeg",
        start: "2021-01",
        end: "2021-06",
        bullets: [
          "Développement du frontend et du backend d'une application web en microservices pour la vente de cellulaires (React et TypeScript).",
          "Amélioration des processus DevOps (Bash, Travis CI, déploiements Kubernetes, IaC, documentation).",
          "Amélioration de la performance : analyse des journaux, centralisation d'un service redondant, optimisation de modules.",
          "Accompagnement des développeurs en DevOps (présentations, soutien, revues de code, diagnostic).",
          "Implémentation de NFS, d'une base NoSQL et d'un service de flux d'événements sur Kubernetes (MongoDB, Kafka).",
        ],
        projects: [
          {
            label: "Services et composants Kubernetes",
            text: "NFS, volumes, règles réseau, certificats TLS, Elasticsearch, MongoDB, Kafka et Istio.",
          },
          {
            label:
              "Plateforme de vente, réparation et assistance pour cellulaires",
            text: "Analyse, développement et optimisation sur Kubernetes et GCP.",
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
        title: "Développeur",
        company: "Industrielle Alliance",
        location: "Québec",
        start: "2018-10",
        end: "2019-11",
        team: "Secteur comptabilité et fiscalité · Agile (Scrum / Kanban)",
        bullets: [
          "Formulaire en ligne de transmission de factures PDF, sécurisé par analyse antivirus et conversion d'image (Angular, TypeScript, ASP.NET MVC, MySQL).",
          "Formulaire de paiement par carte de crédit relié à l'API Moneris (React, TypeScript).",
          "Fonctionnalités, corrections et mises à niveau d'une application comptable interne.",
          "Scripts de procédure de mise à niveau de bases de données (MySQL, SQL, Oracle).",
          "Intégration continue sur plusieurs niveaux d'environnements (Azure Pipelines, PowerShell).",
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
        title: "Développeur associé",
        company: "Gartner",
        location: "Québec",
        start: "2017-03",
        end: "2018-07",
        bullets: [
          "Mise à niveau d'une plateforme d'extraction de données web (PHP).",
          "Création d'une plateforme de gestion des extracteurs web (architecture orientée services, C#).",
          "Création de scripts d'extraction web (JavaScript, WebdriverIO, Selenium, C#).",
          "Création d'un pipeline de traitement des données extraites (MySQL, RabbitMQ, C#).",
          "Création d'une interface pour consulter les extractions, enregistrer des sources et planifier les exécutions (AngularJS, Socket.IO, AWS OpsWorks).",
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
        title: "Développeur à la pige",
        company: "Business Solutions Lab",
        location: "Québec",
        start: "2016-01",
        end: "2020-11",
        bullets: [
          "Travail à la pige par l'entremise de ma propre entreprise, en parallèle d'emplois salariés : conception, analyse, planification et développement de solutions frontend et backend pour plusieurs clients.",
          "Application pour une lunetterie reliée à un système de réservation et à une application mobile de fidélisation (Java, Spring, Angular, Ionic, PostgreSQL).",
          "Application mobile détectant le type, le motif et les couleurs d'un vêtement à partir d'une photo (OpenCV, Clarifai, Ionic, Node.js).",
          "Tableaux de bord (Angular, TypeScript, Node.js) et connecteur ERP vers l'API Lespac (PHP).",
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
        title: "Administrateur de systèmes junior",
        company: "Wanted Technologies",
        location: "Québec",
        period: "2015 – 2016",
      },
      {
        title: "Technicien informatique (temps partiel)",
        company: "Infospark",
        location: "Berthier-sur-Mer",
        period: "2012 – 2015",
      },
      {
        title: "Spécialiste AQ (stage)",
        company: "Coveo",
        location: "Québec",
        period: "2014",
      },
      {
        title: "Technicien informatique (stage)",
        company: "Multiver",
        location: "Québec",
        period: "2014",
      },
      {
        title: "Administrateur réseau (stage)",
        company: "Développement international Desjardins",
        location: "Lévis",
        period: "2013",
      },
    ],
    education: [
      {
        program:
          "Techniques de l'informatique — gestion de réseaux (alternance travail-études)",
        school: "Cégep Limoilou",
        period: "2011 – 2014",
      },
    ],
  },

  skills: {
    intro: "Regroupées selon le problème qu'elles résolvent.",
    groups: [
      {
        id: "orchestration",
        name: "Conteneurs et orchestration",
        items: [
          "Kubernetes",
          "Docker",
          "Helm",
          "Istio",
          "Charges de travail avec état",
          "Microservices",
        ],
      },
      {
        id: "iac",
        name: "Infrastructure en tant que code",
        items: [
          "Terraform",
          "Salt (SaltStack)",
          "Chef (AWS OpsWorks)",
          "Dépôts d'infra Kubernetes",
          "Générateurs CLI / TUI",
        ],
      },
      {
        id: "cicd",
        name: "CI/CD",
        items: [
          "GitHub Actions",
          "Azure DevOps (pipelines, agents, barrières)",
          "Bitbucket",
          "Drone CI",
          "Travis CI",
          "Git",
        ],
      },
      {
        id: "security",
        name: "Sécurité, identité et secrets",
        items: [
          "Durcissement de grappes",
          "Zero trust (base)",
          "HashiCorp Vault",
          "OIDC · OAuth · SAML · SSO",
          "Auth0",
          "IAM",
          "TLS · cert-manager · ACME",
          "SAST · SCA · DAST · analyse de secrets et d'images",
          "Sigstore / cosign · Kyverno",
        ],
      },
      {
        id: "cloud",
        name: "Plateformes infonuagiques",
        items: [
          "Microsoft Azure (IoT, App Registrations, IAM)",
          "AWS (S3, OpsWorks)",
          "GCP (GKE)",
          "Hybride et multinuage",
        ],
      },
      {
        id: "observability",
        name: "Surveillance et observabilité",
        items: [
          "Prometheus",
          "Grafana",
          "Loki",
          "Pile ELK",
          "Zabbix",
          "Nagios",
          "Analyse de journaux",
          "Optimisation de performance",
        ],
      },
      {
        id: "eventing",
        name: "Messagerie et architecture événementielle",
        items: [
          "Apache Kafka",
          "RabbitMQ (AMQP)",
          "CloudEvents",
          "Publication / abonnement",
          "Correspondance, filtrage et enrichissement",
          "Socket.IO",
        ],
      },
      {
        id: "data",
        name: "Données, cache et stockage",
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
        name: "Backend et API",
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
        name: "Frontend et mobile",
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
        name: "Langages et scripts",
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
        name: "Architecture et pratiques",
        items: [
          "Microservices",
          "Architecture événementielle",
          "SOA",
          "DDD",
          "SOLID",
          "Tests (Mocha, Selenium, WebdriverIO)",
          "Revues de code",
          "Agile (Scrum, Kanban)",
          "Documentation technique",
        ],
      },
    ],
  },

  projects: {
    intro:
      "Des projets libres que vous pouvez lire ligne par ligne, et des mandats professionnels décrits dans la mesure de ce qui peut être partagé publiquement.",
    items: [
      {
        slug: "devsecops-pipeline",
        title: "Pipeline DevSecOps d'entreprise pour GitHub Actions",
        kind: "open-source",
        context: "Implémentation de référence",
        period: "2026",
        summary:
          "SAST, SCA, secrets, analyse d'images de conteneurs et DAST, contrôlés par une seule vérification requise, avec l'image analysée signée et vérifiée à l'admission dans Kubernetes.",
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
          "Validé statiquement (actionlint, shellcheck, exécutions à blanc des outils). L'exécution de bout en bout sur des exécuteurs hébergés et une grappe reste à faire.",
        links: [
          {
            label: "Code source et document d'architecture",
            href: PIPELINE_SRC,
          },
        ],
        pipeline: { discipline: "devsecops", tier: "enterprise" },
        body: [
          {
            type: "paragraph",
            text: "Un pipeline de sécurité de calibre entreprise bâti avec des outils libres. Chaque étape est un workflow réutilisable; une seule vérification agrégée, security-gate, suffit à la protection de branche.",
          },
          { type: "pipeline-diagram" },
          { type: "heading", text: "Principes de conception" },
          {
            type: "definitions",
            items: [
              {
                label: "Moindre privilège",
                text: "permissions: {} à la racine de chaque workflow; chaque tâche n'obtient que ce qu'elle utilise. Les jetons OIDC n'existent que dans la publication et le DAST. Aucun identifiant persistant au checkout.",
              },
              {
                label: "Dépendances immuables",
                text: "Chaque action est épinglée à un SHA de commit de 40 caractères; chaque binaire d'analyse téléchargé est vérifié contre sa somme SHA-256 officielle.",
              },
              {
                label: "Analyser ce qu'on livre",
                text: "L'image est construite une seule fois en archive OCI, analysée sur place, poussée en préservant les empreintes, puis l'empreinte du registre est comparée à celle analysée.",
              },
              {
                label: "Deux moteurs là où un oubli coûte cher",
                text: "CodeQL + Semgrep, Gitleaks + TruffleHog, Trivy + Grype, Dependency Review + OSV-Scanner.",
              },
              {
                label: "Bloquer sur le signal, tout rapporter",
                text: "Tous les résultats vont dans Code Scanning en SARIF; les barrières ne bloquent que sur des catégories fiables et actionnables.",
              },
              {
                label: "Aucun identifiant pour le code non fiable",
                text: "Les PR de forks et de Dependabot passent toutes les barrières statiques, mais jamais la publication ni le DAST.",
              },
            ],
          },
          { type: "heading", text: "Politique des barrières" },
          {
            type: "table",
            columns: [
              "Catégorie",
              "Bloque la fusion si…",
              "Rapporté sans bloquer",
            ],
            rows: [
              [
                "Secrets",
                "Tout résultat Gitleaks dans la plage · identifiant TruffleHog vérifié (actif)",
                "Candidats non vérifiés",
              ],
              [
                "SAST",
                "Alerte CodeQL au seuil du ruleset · nouvelle erreur Semgrep",
                "Avertissements, résultats moins précis",
              ],
              [
                "SCA",
                "Nouvelle dépendance avec avis ≥ élevé · licence refusée",
                "Inventaire existant (OSV)",
              ],
              [
                "Conteneur",
                "HIGH / CRITICAL corrigeable selon Trivy ou Grype · secret dans l'image",
                "Non corrigeables et sévérités moindres",
              ],
              [
                "DAST",
                "Toute alerte ZAP de risque élevé ou erreur de plan",
                "Alertes moyennes (avertissement)",
              ],
              [
                "Intégrité",
                "Empreinte différente · échec d'auto-vérification de signature ou d'attestation",
                "—",
              ],
            ],
          },
          {
            type: "heading",
            text: "Intégrité de la chaîne d'approvisionnement",
          },
          {
            type: "list",
            items: [
              "Signature cosign sans clé liée à l'identité du workflow de publication : un jeton de registre volé ne peut pas produire une image admissible.",
              "SBOM CycloneDX et résultats de vulnérabilités Trivy joints comme attestations signées sur l'empreinte de l'image.",
              "Une ImageValidatingPolicy Kyverno vérifie la signature et les deux attestations à l'admission et fige les étiquettes en empreintes.",
              "L'épinglage par SHA n'a rien de théorique : en mars 2026, la plupart des étiquettes de trivy-action ont été réécrites vers des commits voleurs d'identifiants (GHSA-69fq-xp46-6x23). Les pipelines épinglés par étiquette les ont exécutés.",
            ],
          },
          { type: "heading", text: "DAST dans un espace de noms éphémère" },
          {
            type: "paragraph",
            text: "L'OIDC de GitHub assume un rôle AWS associé à une entrée d'accès EKS au périmètre restreint. Chaque exécution crée un espace de noms avec Pod Security restricted, un quota de ressources et un egress refusé par défaut, installe le chart par empreinte et l'atteint par port-forward pour que la cible ne soit jamais exposée. ZAP exécute un plan Automation Framework; le nettoyage s'exécute toujours, et un concierge nocturne supprime les orphelins.",
          },
          {
            type: "callout",
            tone: "info",
            title: "État réel",
            text: "Validé statiquement : actionlint, shellcheck, analyse des configurations, vérification des sommes de contrôle et exécutions à blanc de Gitleaks, TruffleHog, Semgrep, OSV et de la logique de la barrière. Pas encore validé : une exécution complète sur des exécuteurs hébergés par GitHub, la signature dans un registre, le schéma Kyverno sur une grappe réelle et les codes de sortie de ZAP. Les limites connues sont documentées dans le code source.",
          },
        ],
      },
      {
        slug: "portfolio-platform",
        title: "Ce portfolio, traité comme une plateforme",
        kind: "open-source",
        context: "Projet personnel",
        period: "2026",
        summary:
          "Une application monopage prérendue sur GitHub Pages, livrée avec la même rigueur de sécurité qu'un logiciel de production.",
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
        links: [{ label: "Code source", href: REPO_URL }],
        body: [
          {
            type: "paragraph",
            text: "Le site est une application React Router 8 en mode framework, sans rendu serveur à l'exécution et avec chaque route prérendue au build. Les liens profonds renvoient du vrai HTML avec un statut HTTP 200, puis s'hydratent en SPA côté client.",
          },
          { type: "heading", text: "Décisions d'architecture" },
          {
            type: "definitions",
            items: [
              {
                label: "Prérendu plutôt que l'astuce de redirection 404",
                text: "L'astuce courante pour les SPA sur GitHub Pages sert chaque lien profond via 404.html avec un statut 404. Prérendre chaque route connue l'évite; 404.html ne sert qu'aux adresses réellement inconnues.",
              },
              {
                label: "Le contenu est une donnée typée",
                text: "Les contenus anglais et français implémentent la même interface TypeScript : une traduction manquante fait échouer le build. Le contenu est chargé par des loaders au build et n'est jamais livré en un seul gros paquet.",
              },
              {
                label: "Une Content Security Policy sans serveur",
                text: "GitHub Pages ne permet pas de définir d'en-têtes de réponse. Une étape de build calcule l'empreinte de chaque script en ligne et injecte une balise meta CSP stricte dans chaque page prérendue; un script de vérification fait échouer la CI en cas d'écart.",
              },
              {
                label: "Surface de dépendances minimale",
                text: "Aucun framework d'interface, aucun framework CSS, aucune police web, aucune requête vers des tiers. Moins de paquets, moins d'avis de sécurité, des pages plus rapides.",
              },
            ],
          },
          { type: "heading", text: "Pipeline de livraison" },
          {
            type: "list",
            items: [
              "Barrière de qualité : Prettier, ESLint, TypeScript strict, Vitest, build de production et vérification post-build.",
              "Barrière de sécurité : Gitleaks et TruffleHog, CodeQL (TypeScript et Actions) et Semgrep, Dependency Review et OSV-Scanner — des workflows réutilisables issus du projet de pipeline DevSecOps.",
              "Déploiement par les actions officielles de GitHub Pages, seulement depuis main et seulement après le succès des deux barrières. Toutes les actions sont épinglées par SHA et tenues à jour par Dependabot.",
            ],
          },
        ],
      },
      {
        slug: "kubernetes-platform-transition",
        title: "Transition Kubernetes, durcissement et SSO",
        kind: "professional",
        context: "Focus By Telus · Équipe Infrastructure",
        period: "2023 – 2026",
        summary:
          "Migration de services Node.js et de bibliothèques partagées vers Kubernetes, durcissement des grappes selon un modèle zero trust de base et intégration de l'identité à travers la plateforme.",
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
          { type: "heading", text: "Portée" },
          {
            type: "list",
            items: [
              "Adaptation de backends, de bibliothèques partagées et d'applications Node.js en microservices compatibles avec Kubernetes.",
              "Durcissement des grappes Kubernetes et implémentation d'un modèle zero trust de base.",
              "Mise en place d'OpenID Connect sur MinIO et HashiCorp Vault, et de l'authentification unique SAML sur Azure.",
              "Ajout d'une couche de cache Redis devant les requêtes de sessions en base de données pour améliorer la performance du fournisseur d'identité.",
              "Exploration et implémentation d'un dépôt d'infrastructure Kubernetes (IaC).",
              "Évaluation d'options de stockage et de bases de données : MinIO, SeaweedFS, Longhorn, Ceph et Vitess.",
              "Documentation de l'infrastructure, de l'IaC, des bibliothèques et des applications pour soutenir la transition.",
            ],
          },
          {
            type: "callout",
            tone: "info",
            title: "À propos de ce résumé",
            text: "Travail réalisé pour un employeur : décrit au niveau de détail qui peut être partagé publiquement. Je peux en dire davantage en entrevue.",
          },
        ],
      },
      {
        slug: "pipeline-manifest-generator",
        title: "Générateur de pipelines CI et de manifestes Kubernetes",
        kind: "professional",
        context: "Focus By Telus · Équipe Infrastructure",
        period: "2023 – 2026",
        summary:
          "Un outil CLI / TUI qui génère des pipelines CI, de la configuration Kubernetes et des fichiers de manifeste, pour que chaque service s'intègre à la plateforme de la même façon.",
        tags: [
          "CLI / TUI",
          "TypeScript",
          "Node.js",
          "Kubernetes",
          "CI/CD",
          "Habilitation des développeurs",
        ],
        links: [],
        body: [
          {
            type: "paragraph",
            text: "Migrer de nombreuses applications Node.js vers Kubernetes implique d'écrire de nombreux fichiers de pipeline et de manifeste. Le générateur en fait une étape guidée et reproductible plutôt que des copies écrites à la main.",
          },
          {
            type: "list",
            items: [
              "Génère des définitions de pipelines CI, de la configuration Kubernetes et des fichiers de manifeste.",
              "Interfaces en ligne de commande et en mode texte (TUI).",
              "Fait partie du travail d'habilitation des développeurs de l'équipe plateforme, avec la documentation, les présentations et les revues de code.",
            ],
          },
        ],
      },
      {
        slug: "azure-iot-self-service",
        title: "Plateforme libre-service d'environnements Azure IoT",
        kind: "professional",
        context: "Bell Canada · IdO",
        period: "2021 – 2022",
        summary:
          "Preuve de concept permettant aux équipes de solutions de provisionner un environnement Azure IoT complet en un clic plutôt que de monter l'infrastructure à la main.",
        tags: [
          "Azure IoT",
          "Terraform",
          "Plateforme en tant que service",
          "Orchestration par DAG",
          "Pipelines",
        ],
        links: [],
        body: [
          {
            type: "paragraph",
            text: "Réalisée au sein d'une équipe multidisciplinaire. Le provisionnement était orchestré par des DAG et des pipelines de modèles, et l'environnement lui-même était défini en Terraform.",
          },
          {
            type: "definitions",
            items: [
              {
                label: "Problème",
                text: "Chaque équipe de solutions montait son infrastructure Azure IoT à la main.",
              },
              {
                label: "Approche",
                text: "Gabarits d'environnement en Terraform, pilotés par des pipelines orchestrés par DAG.",
              },
              {
                label: "Résultat",
                text: "Une preuve de concept fonctionnelle de provisionnement en un clic.",
              },
            ],
          },
        ],
      },
      {
        slug: "iot-device-registry-sync",
        title: "Registre d'appareils IdO — synchronisation d'inventaire",
        kind: "professional",
        context: "Bell Canada · IdO",
        period: "2021 – 2022",
        summary:
          "Un service événementiel qui consomme, route et publie les événements d'inventaire d'appareils, avec correspondance, filtrage et enrichissement des données.",
        tags: [
          "Événementiel",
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
              "Analyse, développement et implémentation du service de consommation, de routage et de publication.",
              "Correspondance, filtrage et enrichissement des données entre les sources d'inventaire et le registre d'appareils.",
              "Preuves de concept et PMV autour de CloudEvents et du registre d'appareils, avec documentation.",
              "Livré par des pipelines Docker, Helm, Kubernetes et Terraform; déploiement en production et soutien.",
            ],
          },
        ],
      },
      {
        slug: "gke-microservice-platform",
        title: "Plateforme de microservices sur GKE",
        kind: "professional",
        context: "Commetix Systems",
        period: "2021",
        summary:
          "Plateforme de vente, de réparation et d'assistance pour appareils mobiles : développement applicatif en React et TypeScript, et les services avec état et le réseau sous-jacents sur Kubernetes.",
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
              "Implémentation de NFS, de volumes, de règles réseau, de certificats TLS, d'Elasticsearch, de MongoDB, de Kafka et d'Istio sur Kubernetes.",
              "Développement de services frontend et backend en React, TypeScript et Node.js avec PostgreSQL.",
              "Amélioration de la performance par l'analyse des journaux, la centralisation d'un service redondant et l'optimisation de modules.",
              "Amélioration des processus DevOps : Bash, Travis CI, déploiements Kubernetes, IaC et documentation.",
            ],
          },
        ],
      },
      {
        slug: "ntnrt",
        title: "NTNRT — le moteur de FactualReport",
        kind: "open-source",
        context: "Projet personnel",
        period: "2026",
        summary:
          "Transforme un récit à la première personne en rapport neutre, à l'aide de règles fixes, et distingue ce que la personne a vu de ce que d'autres ont dit. Comprend une ligne de commande, une interface de terminal et un serveur de tâches avec une API.",
        cover: {
          file: "ntnrt-tui.webp",
          width: 1600,
          height: 927,
          alt: "L'interface de terminal montre des tâches en attente, une tâche en cours à 70 pour cent avec ses étapes, et des tâches terminées",
          frame: "terminal",
        },
        tags: [
          "Python",
          "TALN",
          "spaCy",
          "Redis Streams",
          "API REST",
          "CLI / TUI",
          "systemd",
          "GitHub Actions",
        ],
        status:
          "Pré-alpha (0.15.0). Une personne doit comparer chaque rapport avec le récit d'origine.",
        links: [
          {
            label: "Code source",
            href: "https://github.com/cyberpunk042/Narrative-to-Neutral-Report-Transformer",
          },
          {
            label: "Ce qui fonctionne et ce qui ne fonctionne pas (en anglais)",
            href: "https://github.com/cyberpunk042/Narrative-to-Neutral-Report-Transformer/blob/main/docs/STATE_OF_NTNRT.md",
          },
        ],
        body: [
          {
            type: "paragraph",
            text: "On doit souvent décrire un événement difficile sous une forme que les autres prendront au sérieux. NTNRT (Narrative-to-Neutral Report Transformer) réécrit un tel récit en mots neutres. Il ne décide pas de ce qui s'est passé : c'est un outil de formulation, pas de vérité. Il traite pour l'instant les textes en anglais.",
          },
          {
            type: "rewrite",
            columns: ["Ce qui a été écrit", "Ce que le rapport en fait"],
            rows: [
              {
                written:
                  "Officer Smith grabbed me and shouted that I was resisting.",
                mark: "shouted that I was resisting",
                kind: "Événement observé",
                report: "Officer Smith grabbed Reporter.",
              },
              {
                written: "I did not hit him.",
                kind: "Démenti, dans les mots de la personne",
                report: "I did not hit him.",
              },
              {
                written: "The thug tore my jacket for no reason.",
                mark: "thug",
                kind: "Formulation neutre",
                report:
                  "The individual tore my jacket -- reporter states no cause was given --",
              },
              {
                written: "Maybe his partner saw it.",
                kind: "Dit avec une réserve : incertain",
                report: "Maybe his partner saw it",
              },
            ],
            caption:
              "Vraie sortie de NTNRT 0.15.0 pour un récit inventé, en anglais. Que la personne « résistait » est ce que l'agent a crié : cela n'est donc pas inscrit comme événement.",
          },
          { type: "heading", text: "Fonctionnement" },
          {
            type: "definitions",
            items: [
              {
                label: "Des règles, pas une boîte noire",
                text: "31 étapes s'exécutent sur une représentation intermédiaire typée, avec les règles en YAML. Le même texte donne le même rapport, sur l'ordinateur de l'exploitant. Une révision par un modèle de langage est optionnelle et désactivée par défaut.",
              },
              {
                label: "Qui l'a dit compte",
                text: "Si un agent crie que la personne résiste, le rapport n'inscrit pas « a résisté » parmi les événements. Un démenti reste un démenti, et les accusations qu'il reconnaît sont signalées comme telles.",
              },
              {
                label: "Chaque ligne a une source",
                text: "Chaque ligne du rapport indique les phrases dont elle provient, pour qu'on puisse la comparer au récit.",
              },
              {
                label: "Les noms peuvent rester dehors",
                text: "Les noms, les lieux et les numéros peuvent être conservés, retirés, ou remplacés par des étiquettes et stockés à part.",
              },
            ],
          },
          { type: "heading", text: "Le serveur de tâches" },
          {
            type: "flow",
            groups: [
              {
                label: "Vous",
                parts: [
                  {
                    label: "Navigateur",
                    text: "la plateforme, ou toute application web",
                  },
                  { label: "Terminal", text: "fr, et fr tui" },
                ],
              },
              {
                label: "API",
                parts: [{ label: "fr web", text: "HTTP, schéma publié" }],
              },
              {
                label: "File",
                parts: [
                  {
                    label: "Redis Streams",
                    text: "réservations, reprises, limites",
                  },
                ],
              },
              {
                label: "Démon",
                parts: [
                  {
                    label: "Travailleurs",
                    text: "un processus chacun, remplacé après un plantage",
                  },
                ],
              },
              {
                label: "Moteur",
                parts: [
                  {
                    label: "31 étapes",
                    text: "règles en YAML, représentation typée",
                  },
                ],
                strong: true,
              },
            ],
            caption:
              "D'un texte à son rapport. Les travailleurs ne partagent que la file et le stockage.",
          },

          {
            type: "list",
            items: [
              "Un démon prend les rapports dans une file Redis Streams, avec un processus du système par travailleur. Un travailleur qui plante est remplacé, et une tâche qui échoue sans cesse est abandonnée au lieu de bloquer les autres.",
              "La ligne de commande, l'interface de terminal et les applications web utilisent le même démon. Son API HTTP a un schéma publié.",
              "Sur quatre cœurs, le passage des fils d'exécution aux processus et de Python 3.11 à 3.14 a fait monter le débit de 85 à 692 rapports par minute, avec des rapports identiques.",
              "Une seule commande l'installe sous forme de services systemd isolés.",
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
                  alt: "L'interface de terminal montre des tâches en attente, une tâche en cours à 70 pour cent avec ses étapes, et des tâches terminées",
                  frame: "terminal",
                },
                caption:
                  "L'interface de terminal au travail : un long récit à 70 %, avec l'étape en cours.",
              },
            ],
          },
          {
            type: "bars",
            title: "Rapports par minute, quatre cœurs",
            items: [
              { label: "Python 3.11, 3 fils d'exécution", value: 85 },
              { label: "Python 3.11, 4 processus", value: 559 },
              { label: "Python 3.14, 3 processus", value: 692, strong: true },
              { label: "Python 3.14, 4 processus", value: 878 },
            ],
            caption:
              "Mesuré sur une machine à quatre cœurs; chaque configuration a donné les mêmes rapports. L'installateur garde un cœur libre : c'est la troisième ligne.",
          },
          { type: "heading", text: "Vérification" },
          {
            type: "list",
            items: [
              "Plus de 3 200 tests, une suite de tests de résistance, l'analyse statique et la vérification des types à chaque changement, sous Linux et Windows.",
              "La CI l'installe sur un serveur Ubuntu 24.04 neuf, produit un rapport, le met à jour et en produit un autre.",
            ],
          },
          {
            type: "callout",
            tone: "info",
            title: "État réel",
            text: "Il fait encore des erreurs. Sur des récits qui n'avaient pas servi au développement, de 1 à 6 lignes d'événement sur 100 étaient fausses, environ 1 acte sur 3 était manqué, et environ 1 accusation sur 4 passait sans avertissement. Le dépôt documente la façon dont cela a été mesuré.",
          },
        ],
      },
      {
        slug: "factualreport-platform",
        title: "Plateforme FactualReport",
        kind: "open-source",
        context: "Projet personnel",
        period: "2026",
        summary:
          "L'application web bâtie sur NTNRT : une personne écrit ce qui s'est passé, compare le rapport neutre avec ses propres mots et décide qui peut le voir. S'installe sur un serveur autohébergé avec une seule commande.",
        cover: {
          file: "factualreport-home.webp",
          width: 1600,
          height: 1000,
          alt: "La première page, en anglais : « Write what happened. Get it back in neutral words. » À côté, un récit et ce que dit le rapport",
          frame: "window",
        },
        tags: [
          "Python",
          "Flask",
          "Cloudflare Tunnel",
          "systemd",
          "Playwright",
          "Vie privée",
          "Accessibilité",
          "GitHub Actions",
        ],
        status: "Pré-alpha (0.11.0). Il n'y a pas encore de site public.",
        links: [
          {
            label: "Code source",
            href: "https://github.com/cyberpunk042/factualreport-platform",
          },
          {
            label: "Tutoriel : d'un serveur vide à un site (en anglais)",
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
              alt: "La première page, en anglais : « Write what happened. Get it back in neutral words. » À côté, un récit et ce que dit le rapport",
              frame: "window",
            },
            phone: {
              file: "factualreport-phone.webp",
              width: 640,
              height: 1313,
              alt: "Un rapport sur un téléphone, avec ce qui s'est passé et la phrase dont vient chaque ligne",
              frame: "phone",
            },
            caption:
              "La première page, et un rapport sur un téléphone. Toutes les images montrent la vraie application avec un cas inventé.",
          },

          {
            type: "paragraph",
            text: "Le moteur est fait pour les exploitants. La plateforme est faite pour la personne qui a quelque chose à raconter, peut-être sur un téléphone et sous stress. Elle ne parle au moteur que par son API, si bien que l'un peut changer sans l'autre. L'interface est en anglais pour l'instant.",
          },
          { type: "heading", text: "Faite pour la personne qui écrit" },
          {
            type: "gallery",
            items: [
              {
                picture: {
                  file: "factualreport-report.webp",
                  width: 1600,
                  height: 1000,
                  alt: "Un rapport à côté du récit dont il provient. Une ligne est choisie, et la phrase 3 du récit est surlignée",
                  frame: "window",
                },
                caption:
                  "Le rapport à côté du récit : la ligne choisie et sa phrase s'illuminent ensemble.",
              },
            ],
          },

          {
            type: "definitions",
            items: [
              {
                label: "Le rapport à côté du récit",
                text: "On choisit une ligne pour voir les phrases dont elle provient, ou l'inverse. Un texte modifié donne une nouvelle version, et les versions peuvent être comparées.",
              },
              {
                label: "Privé jusqu'au partage",
                text: "Personne d'autre ne voit un rapport tant que son auteur n'a pas créé d'adresse pour lui. Cette adresse ouvre une seule version, avec les noms ou avec des étiquettes, et peut être refermée.",
              },
              {
                label: "Quitter rapidement",
                text: "Chaque page sauf la première a un bouton qui ouvre une page ordinaire à la place. Les brouillons et la liste des rapports ne restent dans le navigateur qu'avec l'accord de la personne.",
              },
              {
                label: "Fonctionne sans JavaScript",
                text: "Écrire, se connecter, lire et télécharger fonctionnent sans lui. Seuls les brouillons et la liste de ses propres rapports en ont besoin.",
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
                  alt: "La page d'écriture, avec le récit dans un grand champ et des conseils à côté",
                  frame: "window",
                },
                caption:
                  "Écrire : une page calme, avec des conseils pour qui ne sait pas par où commencer.",
              },
              {
                picture: {
                  file: "factualreport-how.webp",
                  width: 1600,
                  height: 1000,
                  alt: "Comment le rapport a été fait : les mots retirés ou ajoutés",
                  frame: "window",
                },
                caption:
                  "Comment il a été fait : chaque mot que les règles ont retiré ou ajouté.",
              },
              {
                picture: {
                  file: "factualreport-changes.webp",
                  width: 1600,
                  height: 1000,
                  alt: "Deux versions du récit côte à côte, avec ce qui a été retiré et ajouté",
                  frame: "window",
                },
                caption: "Ce qui a changé entre deux versions du texte.",
              },
              {
                picture: {
                  file: "factualreport-share.webp",
                  width: 1600,
                  height: 1000,
                  alt: "Partager un rapport avec des étiquettes à la place des noms, ou avec les noms",
                  frame: "window",
                },
                caption:
                  "Partager : avec des étiquettes ou avec les noms, et à quoi penser d'abord.",
              },
            ],
          },
          { type: "heading", text: "Sécurité et vie privée" },
          {
            type: "list",
            items: [
              "Connexion sans mot de passe : un code par courriel, valide une seule fois, pendant 10 minutes. La réponse ne révèle pas si une adresse a atteint sa limite.",
              "Les pages indiquent par quelles entreprises passe le texte ou l'adresse, comme le tunnel et le service de courriel.",
              "L'adresse d'un rapport en est la clé : elle est donc tenue hors des journaux, y compris ceux du tunnel.",
            ],
          },
          { type: "heading", text: "Exploitation" },
          {
            type: "list",
            items: [
              "Un seul installateur met en place le moteur et l'application, produit un rapport pour prouver qu'ils fonctionnent, et peut faire du serveur un site derrière un tunnel Cloudflare ou nginx.",
              "Une autovérification essaie le stockage, le démon, un vrai rapport, le courriel et le site depuis l'extérieur.",
              "Chaque changement est testé dans Chromium, Firefox et WebKit, et l'installateur s'exécute sur un serveur Ubuntu 24.04 neuf.",
              "Un rapport d'une page prend moins d'une demi-seconde, et une page du site de 1 à 15 millisecondes.",
            ],
          },
          {
            type: "callout",
            tone: "info",
            title: "État réel",
            text: "L'installation, les mises à jour et les réglages du tunnel sont testés en CI. L'usage réel par le public ne l'est pas : aucun site n'est encore ouvert, et les codes de connexion par SMS sont prévus mais pas réalisés.",
          },
        ],
      },
    ],
  },

  contact: {
    intro:
      "Ouvert aux postes DevOps senior, DevSecOps et ingénierie de plateforme. Le courriel est le moyen le plus rapide de me joindre; un numéro de téléphone est disponible sur demande.",
    languages: "Français et anglais, en contexte professionnel.",
  },
};
