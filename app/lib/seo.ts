import type { MetaDescriptor } from "react-router";
import { BASE_PATH, SITE_ORIGIN } from "../../site.config";
import { IDENTITY } from "../content/identity";

interface SeoData {
  canonical: string;
  alternates: { hrefLang: string; href: string }[];
}

/**
 * Per-page <head> entries: title, description, canonical, hreflang
 * alternates and Open Graph. Pure function of loader data, so prerendered and
 * client-navigated pages emit identical tags.
 */
export function pageMeta(args: {
  title?: string;
  description: string;
  seo: SeoData | undefined;
  locale: string;
}): MetaDescriptor[] {
  const fullTitle = args.title
    ? `${args.title} · ${IDENTITY.name}`
    : IDENTITY.name;
  const tags: MetaDescriptor[] = [
    { title: fullTitle },
    { name: "description", content: args.description },
    { property: "og:type", content: "website" },
    { property: "og:title", content: fullTitle },
    { property: "og:description", content: args.description },
    {
      property: "og:locale",
      content: args.locale === "fr" ? "fr_CA" : "en_CA",
    },
    {
      property: "og:image",
      content: `${SITE_ORIGIN}${BASE_PATH.replace(/\/$/, "")}/og-image.png`,
    },
    { name: "twitter:card", content: "summary_large_image" },
  ];
  if (args.seo) {
    tags.push(
      { tagName: "link", rel: "canonical", href: args.seo.canonical },
      { property: "og:url", content: args.seo.canonical },
      ...args.seo.alternates.map((a) => ({
        tagName: "link" as const,
        rel: "alternate",
        hrefLang: a.hrefLang,
        href: a.href,
      })),
    );
  }
  return tags;
}
