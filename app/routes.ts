import {
  type RouteConfig,
  index,
  prefix,
  route,
} from "@react-router/dev/routes";
import { LOCALES, DEFAULT_LOCALE, type Locale } from "./content/types";

/**
 * The same route modules are mounted once per locale. Each mount needs a
 * unique id; the locale itself is derived from the URL (see routes.manifest).
 */
function localeRoutes(locale: Locale) {
  const id = (name: string) => `${locale}:${name}`;
  return [
    index("routes/home.tsx", { id: id("home") }),
    route("pipelines", "routes/pipelines.tsx", { id: id("pipelines") }),
    route("pipelines/:discipline", "routes/pipeline-discipline.tsx", {
      id: id("pipeline-discipline"),
    }),
    route("pipelines/:discipline/:tier", "routes/pipeline.tsx", {
      id: id("pipeline"),
    }),
    route("infrastructure", "routes/infrastructure.tsx", {
      id: id("infrastructure"),
    }),
    route(
      "infrastructure/:discipline",
      "routes/infrastructure-discipline.tsx",
      {
        id: id("infrastructure-discipline"),
      },
    ),
    route("infrastructure/:discipline/:tier", "routes/stack.tsx", {
      id: id("stack"),
    }),
    route("infrastructure/:discipline/:tier/tutorial", "routes/tutorial.tsx", {
      id: id("tutorial"),
    }),
    route("projects", "routes/projects.tsx", { id: id("projects") }),
    route("projects/:slug", "routes/project.tsx", { id: id("project") }),
    route("experience", "routes/experience.tsx", { id: id("experience") }),
    route("skills", "routes/skills.tsx", { id: id("skills") }),
    route("contact", "routes/contact.tsx", { id: id("contact") }),
  ];
}

export default [
  ...LOCALES.flatMap((locale) =>
    locale === DEFAULT_LOCALE
      ? localeRoutes(locale)
      : prefix(locale, localeRoutes(locale)),
  ),
  // One file's highlighted code, shared by both locales (catalog-file.ts).
  route("catalog-files/*", "routes/catalog-file.ts"),
  route("*", "routes/not-found.tsx"),
] satisfies RouteConfig;
