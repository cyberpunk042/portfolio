import { describe, expect, it } from "vitest";
import { DISCIPLINES, TIERS } from "../app/catalog/ids";
import {
  localeFromPathname,
  pagePath,
  prerenderPaths,
  PAGES,
  pipelinePath,
  PROJECT_SLUGS,
  projectPath,
  switchLocalePath,
} from "../app/routes.manifest";

describe("routes manifest", () => {
  it("builds locale-prefixed page paths", () => {
    expect(pagePath("home", "en")).toBe("/");
    expect(pagePath("home", "fr")).toBe("/fr");
    expect(pagePath("skills", "en")).toBe("/skills");
    expect(pagePath("skills", "fr")).toBe("/fr/skills");
    expect(projectPath("x", "fr")).toBe("/fr/projects/x");
    expect(pipelinePath("en", "mlops")).toBe("/pipelines/mlops");
    expect(pipelinePath("fr", "devops", "startup")).toBe(
      "/fr/pipelines/devops/startup",
    );
  });

  it("detects the locale from the first path segment only", () => {
    expect(localeFromPathname("/")).toBe("en");
    expect(localeFromPathname("/fr")).toBe("fr");
    expect(localeFromPathname("/fr/projects")).toBe("fr");
    expect(localeFromPathname("/projects/fr")).toBe("en");
    expect(localeFromPathname("/french")).toBe("en");
  });

  it.each([
    ["/", "fr", "/fr"],
    ["/fr", "en", "/"],
    ["/projects/devsecops-pipeline", "fr", "/fr/projects/devsecops-pipeline"],
    ["/fr/skills", "en", "/skills"],
    ["/fr/skills", "fr", "/fr/skills"],
    // Prerender sees directory-style paths; the result must not keep the slash.
    ["/pipelines/devops/", "fr", "/fr/pipelines/devops"],
    ["/fr/pipelines/", "en", "/pipelines"],
  ] as const)("switches %s to %s → %s", (from, to, expected) => {
    expect(switchLocalePath(from, to)).toBe(expected);
  });

  it("prerenders every page, project and pipeline in both locales, without duplicates", () => {
    expect(new Set(prerenderPaths).size).toBe(prerenderPaths.length);
    const pipelinePages = DISCIPLINES.length * (1 + TIERS.length);
    expect(prerenderPaths).toHaveLength(
      2 * (PAGES.length + PROJECT_SLUGS.length + pipelinePages),
    );
    expect(prerenderPaths).toContain("/fr/pipelines/mlops/enterprise");
  });
});
