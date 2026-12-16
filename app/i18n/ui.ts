/**
 * Interface strings (chrome, labels, 404). Small by design: it ships in the
 * client bundle because the header, footer and 404 page render on every URL,
 * including ones that were not prerendered. Long-form content lives in
 * app/content/*.server.ts and reaches the client only through loaders.
 */
import type { Locale, YearMonth } from "../content/types";
import type { PageKey } from "../routes.manifest";

export interface UiStrings {
  htmlLang: string;
  skipToContent: string;
  primaryNav: string;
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
    ctaProjects: string;
    ctaContact: string;
  };
  projects: {
    openSource: string;
    professional: string;
    readMore: string;
    back: string;
    status: string;
    links: string;
    stack: string;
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
    primaryNav: "Primary",
    nav: {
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
      ctaProjects: "See the work",
      ctaContact: "Get in touch",
    },
    projects: {
      openSource: "Open source",
      professional: "Professional work",
      readMore: "Read the write-up",
      back: "All projects",
      status: "Status",
      links: "Links",
      stack: "Stack",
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
    primaryNav: "Principale",
    nav: {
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
      ctaProjects: "Voir les réalisations",
      ctaContact: "Me joindre",
    },
    projects: {
      openSource: "Code source ouvert",
      professional: "Mandats professionnels",
      readMore: "Lire le résumé",
      back: "Tous les projets",
      status: "État",
      links: "Liens",
      stack: "Technologies",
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
