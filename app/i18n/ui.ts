/**
 * Interface strings (chrome, labels, 404). Small by design: it ships in the
 * client bundle because the header, footer and 404 page render on every URL,
 * including ones that were not prerendered. Long-form content lives in
 * app/content/*.server.ts and reaches the client only through loaders.
 */
import type { Locale, YearMonth } from "../content/types";
import type { PageKey } from "../routes.manifest";

/** Singular/plural pair; every count rendered in the catalogue is ≥ 1. */
export interface Plural {
  one: string;
  other: string;
}

/** "1 job", "7 jobs". */
export function count(n: number, forms: Plural): string {
  return `${String(n)} ${n === 1 ? forms.one : forms.other}`;
}

export interface UiStrings {
  htmlLang: string;
  skipToContent: string;
  /** Toolbar over selected text: ask an assistant about the passage. */
  selectionAsk: {
    label: string;
    claude: string;
    chatgpt: string;
    newTab: string;
  };
  primaryNav: string;
  breadcrumb: string;
  nav: Record<Exclude<PageKey, "home">, string>;
  homeLabel: string;
  switchLocale: { label: string; short: string; ariaLabel: string };
  availableFrom: string;
  present: string;
  months: readonly string[];
  home: {
    highlights: string;
    coreStack: string;
    featured: string;
    allProjects: string;
    catalogIntro: string;
    openCatalog: string;
    ctaCatalog: string;
    ctaProjects: string;
    ctaContact: string;
  };
  projects: {
    openSource: string;
    professional: string;
    readMore: string;
    status: string;
    links: string;
    stack: string;
    inCatalogue: string;
  };
  experience: {
    projects: string;
    earlier: string;
    education: string;
    stack: string;
  };
  skills: { title: string };
  contact: {
    email: string;
    github: string;
    languages: string;
    location: string;
    availability: string;
  };
  footer: { source: string; builtWith: string };
  notFound: { title: string; text: string; home: string };
  error: { title: string; text: string };
  catalog: {
    title: string;
    intro: string;
    matrixCaption: string;
    discipline: string;
    tier: string;
    team: string;
    open: string;
    compare: string;
    compareLink: string;
    /** Accessible name of the end-of-page pager on a pipeline page. */
    pagerLabel: string;
    backToTop: string;
    threePipelines: string;
    /** Heading of a discipline's pipelines while some tiers are still to come. */
    publishedPipelines: string;
    /** Note on a discipline whose tiers are not all published yet. */
    partial: string;
    /** Index link to a discipline that has nothing to compare yet. */
    disciplineLink: string;
    /** Switcher label of an unpublished pipeline. */
    notPublished: string;
    compareIntro: string;
    control: string;
    onThisPage: string;
    currentSection: string;
    overview: string;
    graph: string;
    graphIntro: string;
    readme: string;
    readmeLanguageNote: string;
    files: string;
    filesIntro: string;
    rootFiles: string;
    engineers: string;
    fileCount: Plural;
    source: string;
    /** Files section: a file's code is fetched when the reader opens it. */
    fileLoading: string;
    fileLoadFailed: string;
    fileOnGitHub: string;
    /** Files section: "Explain on Claude / ChatGPT" buttons per file. */
    fileExplain: {
      label: string;
      claude: string;
      chatgpt: string;
      newTab: string;
    };
    status: Record<"statically-validated" | "executed", string>;
    /** Link to the public record of a real run, beside an `executed` status. */
    evidence: string;
    stack: string;
    controls: string;
    /** Index cards: the problem an example solves, and how it works. */
    cardWhy: string;
    cardHow: string;
    /** Index cards: what a pipeline is, before its size. */
    cardKind: string;
    controlCount: Plural;
    triggers: string;
    jobs: Plural;
    reusable: string;
    calls: string;
    environment: string;
    conditional: string;
    matrix: string;
    steps: Plural;
    lines: Plural;
    needs: string;
    included: string;
    notIncluded: string;
    previous: string;
    next: string;
  };
  infra: {
    title: string;
    intro: string;
    /** Shown for a discipline whose stacks are not published yet. */
    planned: string;
    /** Accessible name of an unpublished cell in the switcher. */
    notPublished: string;
    stacks: string;
    compareIntro: string;
    compareLink: string;
    pagerLabel: string;
    graph: string;
    graphIntro: string;
    inventory: string;
    inventoryIntro: string;
    declaredHere: string;
    remoteModule: string;
    roots: Plural;
    resources: Plural;
    dataSources: Plural;
    modules: Plural;
    filesIntro: string;
    status: Record<"statically-validated" | "executed", string>;
    /** Link to the public record of a real run, beside an `executed` status. */
    evidence: string;
    clouds: string;
    pipeline: string;
    /** Link from the pipelines index and discipline pages to the matching infrastructure page (UX-18). */
    toInfrastructure: string;
    /** Link from the infrastructure index and discipline pages to the matching pipelines page (UX-18). */
    toPipelines: string;
    /** Link from a pipeline page to its stack. */
    deploysTo: string;
    /** A stack's TUTORIAL.md, on its own page (routes/tutorial.tsx). */
    tutorial: {
      title: string;
      /** Link from the stack's and the pipeline's pages. */
      link: string;
      lead: string;
      steps: string;
      /** Empty in English: the tutorial is written in English. */
      languageNote: string;
    };
    /** Home page section. */
    homeIntro: string;
    open: string;
    /** Index cards: "Terraform on" + the providers, e.g. "Google Cloud". */
    cardKind: string;
    /** Index cards: the visible call to action of a stack card. */
    openStack: string;
  };
  pipeline: {
    title: string;
    stage: string;
    trusted: string;
    gate: string;
    gateDetail: string;
    admission: string;
    ciLabel: string;
    runtimeLabel: string;
  };
}

export const UI: Record<Locale, UiStrings> = {
  en: {
    htmlLang: "en-CA",
    skipToContent: "Skip to content",
    selectionAsk: {
      label: "Ask an assistant about the selected passage",
      claude: "Ask Claude",
      chatgpt: "Ask ChatGPT",
      newTab: "opens in a new tab",
    },
    primaryNav: "Primary",
    breadcrumb: "Breadcrumb",
    nav: {
      pipelines: "Pipelines",
      infrastructure: "Infrastructure",
      projects: "Projects",
      experience: "Experience",
      skills: "Skills",
      contact: "Contact",
    },
    homeLabel: "Home",
    switchLocale: {
      label: "Français",
      short: "FR",
      ariaLabel: "Lire cette page en français",
    },
    availableFrom: "Available from",
    present: "Present",
    months: [
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec",
    ],
    home: {
      highlights: "What I bring",
      coreStack: "Core stack",
      featured: "Featured work",
      allProjects: "All projects",
      catalogIntro:
        "Worked examples of delivery pipelines: the automated steps that check a change and ship it (CI/CD). DevOps, DevSecOps, MLOps and LLMOps, each sized for a startup, a scale-up and an enterprise. Real GitHub Actions code, with a diagram of its steps and a page that explains what it does, why, and how.",
      openCatalog: "Open the catalogue",
      ctaCatalog: "Explore the pipeline catalogue",
      ctaProjects: "See projects",
      ctaContact: "Get in touch",
    },
    projects: {
      openSource: "Open source",
      professional: "Professional work",
      readMore: "Read the write-up",
      status: "Status",
      links: "Links",
      stack: "Stack",
      inCatalogue: "Interactive view in the pipeline catalogue",
    },
    experience: {
      projects: "Projects",
      earlier: "Earlier experience",
      education: "Education",
      stack: "Stack",
    },
    skills: { title: "Skills" },
    contact: {
      email: "Email",
      github: "GitHub",
      languages: "Languages",
      location: "Location",
      availability: "Availability",
    },
    footer: {
      source: "Source",
      builtWith: "Prerendered SPA · React Router · GitHub Pages",
    },
    notFound: {
      title: "Page not found",
      text: "This address does not match any page on this site.",
      home: "Back to the home page",
    },
    error: {
      title: "Something went wrong",
      text: "An unexpected error occurred while rendering this page.",
    },
    catalog: {
      title: "Pipeline catalogue",
      intro:
        "A pipeline is the automation that checks every code change and delivers it to users. Here are pipelines for DevOps, DevSecOps, MLOps and LLMOps, each written for three company sizes. Each page starts with what the pipeline is, the problem it solves and how it works, with a glossary of the terms it uses. Everything on it is generated from the real GitHub Actions code in this repository, so the page and the code always match.",
      matrixCaption: "Pipelines by discipline and company size",
      discipline: "Discipline",
      tier: "Company size",
      team: "Team",
      open: "Open the pipeline",
      compare: "Controls by company size",
      compareLink: "Compare the 3 sizes",
      pagerLabel: "Other sizes of this pipeline",
      backToTop: "Back to top",
      threePipelines: "The three pipelines",
      publishedPipelines: "The pipelines published so far",
      partial:
        "New discipline, published one company size at a time: the larger sizes are being written and will appear here.",
      disciplineLink: "About this discipline",
      notPublished: "not published yet",
      compareIntro:
        "What each tier adds, and why. A control appears only at the size where it pays for itself.",
      control: "Control",
      onThisPage: "On this page",
      currentSection: "Current section",
      overview: "Overview",
      graph: "Pipeline graph",
      graphIntro:
        "Jobs and their dependencies, computed from the workflow files. Columns run left to right in execution order.",
      readme: "Explanation",
      readmeLanguageNote: "",
      files: "Files",
      filesIntro: "Every file of this pipeline, exactly as committed.",
      rootFiles: "Repository root",
      engineers: "Engineers",
      fileCount: { one: "file", other: "files" },
      source: "View on GitHub",
      fileLoading: "Loading the file…",
      fileLoadFailed: "This file could not be loaded.",
      fileOnGitHub: "Open this file on GitHub",
      fileExplain: {
        label: "Explain this file with an assistant",
        claude: "Explain on Claude",
        chatgpt: "Explain on ChatGPT",
        newTab: "opens in a new tab",
      },
      status: {
        "statically-validated":
          "Statically validated (actionlint, shellcheck, zizmor, pinned SHAs); not executed end to end",
        executed: "Executed end to end",
      },
      evidence: "See the run's evidence",
      stack: "Stack",
      controls: "Controls",
      cardWhy: "Why",
      cardHow: "How it works",
      cardKind: "GitHub Actions pipeline",
      controlCount: { one: "control", other: "controls" },
      triggers: "Triggers",
      jobs: { one: "job", other: "jobs" },
      reusable: "reusable workflow",
      calls: "calls",
      environment: "environment",
      conditional: "conditional",
      matrix: "matrix",
      steps: { one: "step", other: "steps" },
      lines: { one: "line", other: "lines" },
      needs: "needs",
      included: "Included",
      notIncluded: "Not included",
      previous: "Smaller tier",
      next: "Larger tier",
    },
    infra: {
      title: "Infrastructure catalogue",
      intro:
        "The cloud resources each pipeline of the catalogue runs on, written as Terraform code instead of being clicked together: accounts, networks, clusters, registries, the identities the pipeline signs in with, and its GitHub settings. Each page starts with what the stack creates, the problem it solves and how it works, with a glossary. Every change goes through a reviewed pull request, and the page is generated from the code at build time.",
      planned:
        "Planned. The infrastructure for these pipelines is not published yet.",
      notPublished: "not published yet",
      stacks: "The stacks",
      compareIntro:
        "What each size adds to the infrastructure, and why. A control appears only at the size where it pays for itself.",
      compareLink: "Compare the sizes",
      pagerLabel: "Other sizes of this infrastructure",
      graph: "Change workflow",
      graphIntro:
        "The jobs that check, plan and apply this infrastructure, computed from its workflow files. Columns run left to right in execution order.",
      inventory: "Resource inventory",
      inventoryIntro:
        "Every Terraform root (each with its own state), in apply order, and the resource blocks it declares, directly and through the modules it calls. Read from the .tf files at build time. Counts are blocks, not instances: count and for_each create several instances of some of them on apply.",
      declaredHere: "Declared in this root",
      remoteModule: "remote module",
      roots: { one: "root", other: "roots" },
      resources: { one: "resource block", other: "resource blocks" },
      dataSources: { one: "data source", other: "data sources" },
      modules: { one: "module", other: "modules" },
      filesIntro: "Every file of this stack, exactly as committed.",
      status: {
        "statically-validated":
          "Statically validated (fmt, validate, terraform test with mock providers, TFLint, Trivy, Checkov); not applied to a real account",
        executed: "Applied to a real account",
      },
      evidence: "See the run's evidence",
      clouds: "Providers",
      pipeline: "Pipeline",
      deploysTo: "The infrastructure it deploys to",
      tutorial: {
        title: "Tutorial",
        link: "Tutorial: set it up step by step",
        lead: "How to run this infrastructure and its pipeline in your own accounts, in order: the tools, every value and secret with the command that gives it, the first apply, the first release, what to do when a step fails, and how to remove it all.",
        steps: "Steps",
        languageNote: "",
      },
      toInfrastructure: "The infrastructure these pipelines deploy to",
      toPipelines: "The pipelines that deploy to these stacks",
      homeIntro:
        "The cloud resources those pipelines deploy to, written as Terraform code. Each stack explains what it creates and why, and has its own workflow that previews, checks and applies every change.",
      open: "Open the infrastructure catalogue",
      cardKind: "Terraform on",
      openStack: "Open the stack",
    },
    pipeline: {
      title: "Pipeline topology",
      stage: "Stage",
      trusted: "trusted events only",
      gate: "Single required check",
      gateDetail:
        "Aggregates every stage; skips accepted only for untrusted events",
      admission: "Kubernetes admission",
      ciLabel: "CI",
      runtimeLabel: "Runtime",
    },
  },
  fr: {
    htmlLang: "fr-CA",
    skipToContent: "Aller au contenu",
    selectionAsk: {
      label: "Interroger un assistant sur le passage sélectionné",
      claude: "Demander à Claude",
      chatgpt: "Demander à ChatGPT",
      newTab: "s'ouvre dans un nouvel onglet",
    },
    primaryNav: "Principale",
    breadcrumb: "Fil d’Ariane",
    nav: {
      pipelines: "Pipelines",
      infrastructure: "Infrastructure",
      projects: "Projets",
      experience: "Expérience",
      skills: "Compétences",
      contact: "Contact",
    },
    homeLabel: "Accueil",
    switchLocale: {
      label: "English",
      short: "EN",
      ariaLabel: "Read this page in English",
    },
    availableFrom: "Disponible à partir du",
    present: "Aujourd'hui",
    months: [
      "janv.",
      "févr.",
      "mars",
      "avr.",
      "mai",
      "juin",
      "juill.",
      "août",
      "sept.",
      "oct.",
      "nov.",
      "déc.",
    ],
    home: {
      highlights: "Ce que j'apporte",
      coreStack: "Technologies principales",
      featured: "Réalisations choisies",
      allProjects: "Tous les projets",
      catalogIntro:
        "Des exemples complets de pipelines de livraison : les étapes automatiques qui vérifient un changement et le livrent (CI/CD). DevOps, DevSecOps, MLOps et LLMOps, chacun dimensionné pour une jeune pousse, une entreprise en croissance et une grande entreprise. Du vrai code GitHub Actions, avec un diagramme de ses étapes et une page qui explique ce qu'il fait, pourquoi et comment.",
      openCatalog: "Ouvrir le catalogue",
      ctaCatalog: "Explorer le catalogue de pipelines",
      ctaProjects: "Voir les projets",
      ctaContact: "Me joindre",
    },
    projects: {
      openSource: "Code source ouvert",
      professional: "Mandats professionnels",
      readMore: "Lire le résumé",
      status: "État",
      links: "Liens",
      stack: "Technologies",
      inCatalogue: "Vue interactive dans le catalogue de pipelines",
    },
    experience: {
      projects: "Projets",
      earlier: "Expérience antérieure",
      education: "Formation",
      stack: "Technologies",
    },
    skills: { title: "Compétences" },
    contact: {
      email: "Courriel",
      github: "GitHub",
      languages: "Langues",
      location: "Lieu",
      availability: "Disponibilité",
    },
    footer: {
      source: "Code source",
      builtWith: "SPA prérendue · React Router · GitHub Pages",
    },
    notFound: {
      title: "Page introuvable",
      text: "Cette adresse ne correspond à aucune page de ce site.",
      home: "Retour à l'accueil",
    },
    error: {
      title: "Une erreur est survenue",
      text: "Une erreur inattendue s'est produite lors de l'affichage de cette page.",
    },
    catalog: {
      title: "Catalogue de pipelines",
      intro:
        "Un pipeline est l'automatisation qui vérifie chaque changement de code et le livre aux utilisateurs. En voici pour le DevOps, le DevSecOps, le MLOps et le LLMOps, chacun écrit pour trois tailles d'entreprise. Chaque page commence par ce qu'est le pipeline, le problème qu'il règle et son fonctionnement, avec un glossaire des termes employés. Tout y est généré à partir du vrai code GitHub Actions de ce dépôt : la page et le code concordent toujours.",
      matrixCaption: "Pipelines par discipline et par taille d'entreprise",
      discipline: "Discipline",
      tier: "Taille d'entreprise",
      team: "Équipe",
      open: "Ouvrir le pipeline",
      compare: "Contrôles selon la taille d'entreprise",
      compareLink: "Comparer les 3 tailles",
      pagerLabel: "Autres tailles de ce pipeline",
      backToTop: "Retour en haut",
      threePipelines: "Les trois pipelines",
      publishedPipelines: "Les pipelines publiés à ce jour",
      partial:
        "Nouvelle discipline, publiée une taille d'entreprise à la fois : les tailles supérieures sont en cours d'écriture et apparaîtront ici.",
      disciplineLink: "À propos de cette discipline",
      notPublished: "pas encore publié",
      compareIntro:
        "Ce que chaque palier ajoute, et pourquoi. Un contrôle n'apparaît qu'à la taille où il se rentabilise.",
      control: "Contrôle",
      onThisPage: "Sur cette page",
      currentSection: "Section en cours",
      overview: "Aperçu",
      graph: "Graphe du pipeline",
      graphIntro:
        "Les tâches et leurs dépendances, calculées à partir des fichiers de workflow. Les colonnes se lisent de gauche à droite dans l'ordre d'exécution.",
      readme: "Explication",
      readmeLanguageNote:
        "L'explication détaillée ci-dessous est rédigée en anglais, comme le code qu'elle accompagne.",
      files: "Fichiers",
      filesIntro:
        "Chaque fichier de ce pipeline, exactement tel que versionné.",
      rootFiles: "Racine du dépôt",
      engineers: "Ingénieurs",
      fileCount: { one: "fichier", other: "fichiers" },
      source: "Voir sur GitHub",
      fileLoading: "Chargement du fichier…",
      fileLoadFailed: "Ce fichier n'a pas pu être chargé.",
      fileOnGitHub: "Ouvrir ce fichier sur GitHub",
      fileExplain: {
        label: "Expliquer ce fichier avec un assistant",
        claude: "Expliquer sur Claude",
        chatgpt: "Expliquer sur ChatGPT",
        newTab: "s'ouvre dans un nouvel onglet",
      },
      status: {
        "statically-validated":
          "Validé statiquement (actionlint, shellcheck, zizmor, SHA épinglés); non exécuté de bout en bout",
        executed: "Exécuté de bout en bout",
      },
      evidence: "Voir les preuves de l'exécution",
      stack: "Technologies",
      controls: "Contrôles",
      cardWhy: "Pourquoi",
      cardHow: "Fonctionnement",
      cardKind: "Pipeline GitHub Actions",
      controlCount: { one: "contrôle", other: "contrôles" },
      triggers: "Déclencheurs",
      jobs: { one: "tâche", other: "tâches" },
      reusable: "workflow réutilisable",
      calls: "appelle",
      environment: "environnement",
      conditional: "conditionnelle",
      matrix: "matrice",
      steps: { one: "étape", other: "étapes" },
      lines: { one: "ligne", other: "lignes" },
      needs: "dépend de",
      included: "Inclus",
      notIncluded: "Non inclus",
      previous: "Palier inférieur",
      next: "Palier supérieur",
    },
    infra: {
      title: "Catalogue d'infrastructure",
      intro:
        "Les ressources infonuagiques sur lesquelles tourne chaque pipeline du catalogue, écrites en code Terraform plutôt que créées à la main : comptes, réseaux, grappes, registres, les identités avec lesquelles le pipeline se connecte, et ses réglages GitHub. Chaque page commence par ce que la pile crée, le problème qu'elle règle et son fonctionnement, avec un glossaire. Chaque changement passe par une pull request relue, et la page est générée à partir du code au build.",
      planned:
        "Prévu. L'infrastructure de ces pipelines n'est pas encore publiée.",
      notPublished: "pas encore publiée",
      stacks: "Les piles",
      compareIntro:
        "Ce que chaque taille ajoute à l'infrastructure, et pourquoi. Un contrôle n'apparaît qu'à la taille où il se rentabilise.",
      compareLink: "Comparer les tailles",
      pagerLabel: "Autres tailles de cette infrastructure",
      graph: "Workflow de changement",
      graphIntro:
        "Les tâches qui vérifient, planifient et appliquent cette infrastructure, calculées à partir de ses fichiers de workflow. Les colonnes se lisent de gauche à droite dans l'ordre d'exécution.",
      inventory: "Inventaire des ressources",
      inventoryIntro:
        "Chaque racine Terraform (chacune avec son propre état), dans l'ordre d'application, et les blocs de ressources qu'elle déclare, directement et par les modules qu'elle appelle. Lu dans les fichiers .tf au build. Les nombres comptent des blocs, pas des instances : count et for_each en multiplient certains à l'application.",
      declaredHere: "Déclarées dans cette racine",
      remoteModule: "module distant",
      roots: { one: "racine", other: "racines" },
      resources: { one: "bloc de ressource", other: "blocs de ressources" },
      dataSources: { one: "source de données", other: "sources de données" },
      modules: { one: "module", other: "modules" },
      filesIntro: "Chaque fichier de cette pile, exactement tel que versionné.",
      status: {
        "statically-validated":
          "Validée statiquement (fmt, validate, terraform test avec fournisseurs simulés, TFLint, Trivy, Checkov); non appliquée à un vrai compte",
        executed: "Appliquée à un vrai compte",
      },
      evidence: "Voir les preuves de l'exécution",
      clouds: "Fournisseurs",
      pipeline: "Pipeline",
      deploysTo: "L'infrastructure sur laquelle il déploie",
      tutorial: {
        title: "Tutoriel",
        link: "Tutoriel : la mise en place pas à pas",
        lead: "Comment faire tourner cette infrastructure et son pipeline dans vos propres comptes, dans l'ordre : les outils, chaque valeur et chaque secret avec la commande qui le fournit, le premier apply, la première mise en production, que faire quand une étape échoue, et comment tout supprimer.",
        steps: "Étapes",
        languageNote:
          "Le tutoriel ci-dessous est rédigé en anglais, comme le code qu'il accompagne.",
      },
      toInfrastructure: "L'infrastructure sur laquelle déploient ces pipelines",
      toPipelines: "Les pipelines qui déploient sur ces piles",
      homeIntro:
        "Les ressources infonuagiques sur lesquelles ces pipelines déploient, écrites en code Terraform. Chaque pile explique ce qu'elle crée et pourquoi, et a son propre workflow qui prévisualise, vérifie et applique chaque changement.",
      open: "Ouvrir le catalogue d'infrastructure",
      cardKind: "Terraform sur",
      openStack: "Ouvrir la pile",
    },
    pipeline: {
      title: "Topologie du pipeline",
      stage: "Étape",
      trusted: "événements de confiance seulement",
      gate: "Seule vérification requise",
      gateDetail:
        "Agrège chaque étape; un saut n'est accepté que pour les événements non fiables",
      admission: "Admission Kubernetes",
      ciLabel: "CI",
      runtimeLabel: "Exécution",
    },
  },
};

/** "2023-04" → "Apr 2023" / "avr. 2023". Deterministic (no Intl) so the
 * prerendered HTML and the hydrated client always produce identical text. */
export function formatYearMonth(value: YearMonth, locale: Locale): string {
  const [year, month] = value.split("-").map(Number);
  const name = UI[locale].months[(month ?? 1) - 1] ?? "";
  return `${name} ${year}`;
}

export function formatPeriod(
  start: YearMonth,
  end: YearMonth | null,
  locale: Locale,
): string {
  const to = end === null ? UI[locale].present : formatYearMonth(end, locale);
  return `${formatYearMonth(start, locale)} – ${to}`;
}

/** "2027-01-05" → "January 5, 2027" / "5 janvier 2027". */
export function formatDate(iso: string, locale: Locale): string {
  const [y, m, d] = iso.split("-").map(Number);
  const long = {
    en: [
      "January",
      "February",
      "March",
      "April",
      "May",
      "June",
      "July",
      "August",
      "September",
      "October",
      "November",
      "December",
    ],
    fr: [
      "janvier",
      "février",
      "mars",
      "avril",
      "mai",
      "juin",
      "juillet",
      "août",
      "septembre",
      "octobre",
      "novembre",
      "décembre",
    ],
  }[locale];
  const month = long[(m ?? 1) - 1] ?? "";
  return locale === "fr"
    ? `${d === 1 ? "1er" : d} ${month} ${y}`
    : `${month} ${d}, ${y}`;
}
