/**
 * Build-time content access. `.server` modules are guaranteed by React Router
 * never to reach the client bundle: content travels to the browser only as the
 * per-route loader data that each prerendered page actually needs.
 */
import { BASE_PATH, SITE_ORIGIN } from "../../site.config";
import { localeFromPathname, switchLocalePath } from "../routes.manifest";
import { en } from "./en.server";
import { fr } from "./fr.server";
import { LOCALES, type Locale, type SiteContent } from "./types";

const CONTENT: Record<Locale, SiteContent> = { en, fr };

/** App-relative pathname of a request (basename stripped, no trailing slash). */
export function appPathname(request: Request): string {
  const { pathname } = new URL(request.url);
  const base = BASE_PATH.replace(/\/$/, "");
  const stripped =
    base && pathname.startsWith(base) ? pathname.slice(base.length) : pathname;
  // Loaders also run for the prerendered client-navigation payloads, whose
  // URLs are "<path>.data" and, for the index route, "/_.data".
  const page = stripped.replace(/\/_\.data$/, "/").replace(/\.data$/, "");
  const clean = page.replace(/\/+$/, "");
  return clean === "" ? "/" : clean;
}

export interface Seo {
  canonical: string;
  alternates: { hrefLang: string; href: string }[];
}

function absolute(appPath: string): string {
  const path = appPath === "/" ? "" : appPath.replace(/^\//, "");
  return `${SITE_ORIGIN}${BASE_PATH}${path}`;
}

export function seoFor(pathname: string): Seo {
  const alternates = LOCALES.map((locale) => ({
    hrefLang: locale === "fr" ? "fr-CA" : "en-CA",
    href: absolute(switchLocalePath(pathname, locale)),
  }));
  const defaultHref = absolute(switchLocalePath(pathname, "en"));
  return {
    canonical: absolute(pathname),
    alternates: [...alternates, { hrefLang: "x-default", href: defaultHref }],
  };
}

/** Everything a page loader needs: locale, its content, and SEO links. */
export function pageContext(request: Request) {
  const pathname = appPathname(request);
  const locale = localeFromPathname(pathname);
  return { locale, pathname, content: CONTENT[locale], seo: seoFor(pathname) };
}

export function getContent(locale: Locale): SiteContent {
  return CONTENT[locale];
}
