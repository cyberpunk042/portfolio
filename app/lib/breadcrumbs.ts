import type { Locale } from "../content/types";
import { UI } from "../i18n/ui";
import { pagePath } from "../routes.manifest";

/**
 * One step of the breadcrumb trail. `to` is null for the current page, which
 * is rendered as text with aria-current="page" (WAI-ARIA APG breadcrumb).
 */
export interface Crumb {
  label: string;
  to: string | null;
}

/**
 * Full trail for a page: Home, the given ancestors, then the current page.
 * Loaders return it as `breadcrumbs`, so it is computed at prerender time and
 * present in the static HTML; the layout renders it (see Breadcrumbs.tsx).
 */
export function breadcrumbTrail(
  locale: Locale,
  ancestors: readonly { label: string; to: string }[],
  current: string,
): Crumb[] {
  return [
    { label: UI[locale].homeLabel, to: pagePath("home", locale) },
    ...ancestors,
    { label: current, to: null },
  ];
}

/** Runtime guard: route loader data is `unknown` to the layout. */
export function breadcrumbsOf(loaderData: unknown): Crumb[] | null {
  if (typeof loaderData !== "object" || loaderData === null) return null;
  const value = (loaderData as { breadcrumbs?: unknown }).breadcrumbs;
  if (!Array.isArray(value) || value.length === 0) return null;
  const valid = value.every(
    (c: unknown) =>
      typeof c === "object" &&
      c !== null &&
      typeof (c as Crumb).label === "string" &&
      (typeof (c as Crumb).to === "string" || (c as Crumb).to === null),
  );
  return valid ? (value as Crumb[]) : null;
}
