import type { Discipline, Tier } from "../catalog/ids";
/**
 * Typed content model. Every locale must satisfy `SiteContent`, so a missing
 * or mistyped translation is a compile error, not a runtime surprise.
 */

export const LOCALES = ["en", "fr"] as const;
export type Locale = (typeof LOCALES)[number];
export const DEFAULT_LOCALE: Locale = "en";

/** ISO year-month, e.g. "2023-04". */
export type YearMonth = `${number}-${number}`;

export interface Link {
  label: string;
  href: string;
}

export interface Highlight {
  label: string;
  text: string;
}

export interface Profile {
  name: string;
  title: string;
  tagline: string;
  location: string;
  /** ISO date the person is available from, or null when not shown. */
  availableFrom: string | null;
  summary: string[];
  highlights: Highlight[];
  coreStack: string[];
}

export interface Role {
  id: string;
  title: string;
  company: string;
  location: string;
  start: YearMonth;
  /** null = ongoing */
  end: YearMonth | null;
  team?: string;
  bullets: string[];
  projects?: Highlight[];
  tech: string[];
}

export interface EarlierRole {
  title: string;
  company: string;
  location: string;
  period: string;
}

export interface Education {
  program: string;
  school: string;
  period: string;
}

export interface SkillGroup {
  id: string;
  name: string;
  items: string[];
}

/** A capture of a real screen, a file of public/images/projects. */
export interface Picture {
  file: string;
  width: number;
  height: number;
  alt: string;
  frame: "window" | "terminal" | "phone";
}

/** One sentence and what the report makes of it. `mark` is what it leaves out or changes. */
export interface Rewrite {
  written: string;
  mark?: string;
  kind: string;
  report: string;
}

export interface Bar {
  label: string;
  value: number;
  strong?: boolean;
}

export interface FlowGroup {
  label: string;
  parts: Highlight[];
  strong?: boolean;
}

/** Structured blocks for project write-ups; rendered by <Blocks />. */
export type Block =
  | { type: "heading"; text: string }
  | { type: "paragraph"; text: string }
  | { type: "list"; items: string[] }
  | { type: "definitions"; items: Highlight[] }
  | { type: "table"; columns: string[]; rows: string[][]; caption?: string }
  | { type: "pipeline-diagram" }
  | { type: "showcase"; main: Picture; phone: Picture; caption: string }
  | { type: "gallery"; items: { picture: Picture; caption: string }[] }
  | {
      type: "rewrite";
      columns: [string, string];
      rows: Rewrite[];
      caption: string;
    }
  | { type: "bars"; title: string; items: Bar[]; caption: string }
  | { type: "flow"; groups: FlowGroup[]; caption: string }
  | { type: "callout"; tone: "info" | "warning"; title: string; text: string };

export type ProjectKind = "open-source" | "professional";

export interface Project {
  slug: string;
  title: string;
  kind: ProjectKind;
  /** Employer or context, shown for professional work. */
  context: string;
  period: string;
  summary: string;
  /** Picture at the top of the project's card. */
  cover?: Picture;
  tags: string[];
  status?: string;
  links: Link[];
  /** The project's page in the pipeline catalogue, when it has one. */
  pipeline?: { discipline: Discipline; tier: Tier };
  body: Block[];
}

export interface SiteContent {
  locale: Locale;
  profile: Profile;
  experience: {
    intro: string;
    roles: Role[];
    earlier: EarlierRole[];
    education: Education[];
  };
  skills: {
    intro: string;
    groups: SkillGroup[];
  };
  projects: {
    intro: string;
    items: Project[];
  };
  contact: {
    intro: string;
    languages: string;
  };
}
