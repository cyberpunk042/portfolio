/**
 * Single source of truth for the site map. Consumed by:
 *   - app/routes.ts            (route tree)
 *   - react-router.config.ts   (build-time prerender list)
 *   - app/components/*         (navigation)
 *   - tests/routes.test.ts     (prerender coverage)
 *
 * Keep this module free of React and of content imports: it is loaded by the
 * build config in Node.
 */
import {
  DISCIPLINES,
  INFRA_DISCIPLINES,
  INFRA_STACKS,
  PIPELINES,
} from "./catalog/ids.ts";
import { LOCALES, DEFAULT_LOCALE, type Locale } from "./content/types.ts";

export const PAGES = [
  "home",
  "pipelines",
  "infrastructure",
  "projects",
  "experience",
  "skills",
  "contact",
] as const;
export type PageKey = (typeof PAGES)[number];

const PAGE_SEGMENT: Record<PageKey, string> = {
  home: "",
  pipelines: "pipelines",
  infrastructure: "infrastructure",
  projects: "projects",
  experience: "experience",
  skills: "skills",
  contact: "contact",
};

/** Project slugs that get their own prerendered page. */
export const PROJECT_SLUGS = [
  "devsecops-pipeline",
  "portfolio-platform",
  "kubernetes-platform-transition",
  "pipeline-manifest-generator",
  "azure-iot-self-service",
  "iot-device-registry-sync",
  "gke-microservice-platform",
  "ntnrt",
  "factualreport-platform",
] as const;
export type ProjectSlug = (typeof PROJECT_SLUGS)[number];

/** URL prefix for a locale ("" for the default locale, "/fr" otherwise). */
export function localePrefix(locale: Locale): string {
  return locale === DEFAULT_LOCALE ? "" : `/${locale}`;
}

/** App-relative path (without basename) for a page in a locale. */
export function pagePath(page: PageKey, locale: Locale): string {
  const segment = PAGE_SEGMENT[page];
  const path = `${localePrefix(locale)}/${segment}`;
  return path === "/" ? "/" : path.replace(/\/$/, "");
}

export function projectPath(slug: string, locale: Locale): string {
  return `${localePrefix(locale)}/projects/${slug}`;
}

/** "/pipelines/devsecops" or, with a tier, "/pipelines/devsecops/startup". */
export function pipelinePath(
  locale: Locale,
  discipline: string,
  tier?: string,
): string {
  return `${localePrefix(locale)}/pipelines/${discipline}${tier ? `/${tier}` : ""}`;
}

/** "/infrastructure/devops" or, with a tier, "/infrastructure/devops/startup". */
export function infrastructurePath(
  locale: Locale,
  discipline: string,
  tier?: string,
): string {
  return `${localePrefix(locale)}/infrastructure/${discipline}${tier ? `/${tier}` : ""}`;
}

/**
 * A stack's tutorial: "/infrastructure/devops/startup/tutorial". One per
 * published stack (TUTORIAL.md beside its README; tests/tutorials.test.ts),
 * covering the stack and the pipeline it is paired with.
 */
export function tutorialPath(
  locale: Locale,
  discipline: string,
  tier: string,
): string {
  return `${infrastructurePath(locale, discipline, tier)}/tutorial`;
}

/** Locale encoded in an app-relative pathname (basename already stripped). */
export function localeFromPathname(pathname: string): Locale {
  const first = pathname.split("/").filter(Boolean)[0];
  return (
    LOCALES.find((l) => l !== DEFAULT_LOCALE && l === first) ?? DEFAULT_LOCALE
  );
}

/**
 * Same page in another locale, preserving the rest of the path.
 * "/projects/x" + fr → "/fr/projects/x"; "/fr/skills" + en → "/skills".
 */
export function switchLocalePath(pathname: string, target: Locale): string {
  // Prerendering requests "/x/" (directory index) while the client sees "/x";
  // normalise so the server-rendered link matches the hydrated one.
  pathname = pathname.length > 1 ? pathname.replace(/\/+$/, "") : pathname;
  const current = localeFromPathname(pathname);
  const rest =
    current === DEFAULT_LOCALE
      ? pathname
      : pathname.slice(localePrefix(current).length) || "/";
  const next = `${localePrefix(target)}${rest === "/" ? "" : rest}`;
  return next === "" ? "/" : next;
}

export const prerenderPaths: string[] = LOCALES.flatMap((locale) => [
  ...PAGES.map((page) => pagePath(page, locale)),
  ...PROJECT_SLUGS.map((slug) => projectPath(slug, locale)),
  ...DISCIPLINES.flatMap((d) => [
    pipelinePath(locale, d),
    // Only published pipelines, like stacks below.
    ...PIPELINES[d].map((t) => pipelinePath(locale, d, t)),
  ]),
  // Only published stacks: an unpublished one has no page, not an empty page.
  ...INFRA_DISCIPLINES.flatMap((d) => [
    infrastructurePath(locale, d),
    ...INFRA_STACKS[d].flatMap((t) => [
      infrastructurePath(locale, d, t),
      tutorialPath(locale, d, t),
    ]),
  ]),
]);
