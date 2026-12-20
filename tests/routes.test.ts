import { describe, expect, it } from "vitest";
import {
  DISCIPLINES,
  INFRA_DISCIPLINES,
  INFRA_STACKS,
  PIPELINES,
  TIERS,
} from "../app/catalog/ids";
import {
  infrastructurePath,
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
    expect(infrastructurePath("en", "devops")).toBe("/infrastructure/devops");
    expect(infrastructurePath("fr", "devops", "enterprise")).toBe(
      "/fr/infrastructure/devops/enterprise",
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

  it("prerenders every page, project, published pipeline, published stack and its tutorial in both locales, without duplicates", () => {
    expect(new Set(prerenderPaths).size).toBe(prerenderPaths.length);
    const pipelinePages = DISCIPLINES.reduce(
      (n, d) => n + 1 + PIPELINES[d].length,
      0,
    );
    // A discipline's page, then each stack's page and its tutorial.
    const stackPages = INFRA_DISCIPLINES.reduce(
      (n, d) => n + 1 + 2 * INFRA_STACKS[d].length,
      0,
    );
    expect(prerenderPaths).toHaveLength(
      2 * (PAGES.length + PROJECT_SLUGS.length + pipelinePages + stackPages),
    );
    expect(prerenderPaths).toContain("/fr/pipelines/mlops/enterprise");
    expect(prerenderPaths).toContain("/infrastructure");
    expect(prerenderPaths).toContain("/fr/infrastructure/devops/enterprise");
    expect(prerenderPaths).toContain(
      "/fr/infrastructure/llmops/enterprise/tutorial",
    );
  });

  it("prerenders no page for an unpublished pipeline", () => {
    for (const d of DISCIPLINES) {
      for (const t of TIERS.filter((t) => !PIPELINES[d].includes(t))) {
        expect(prerenderPaths).not.toContain(pipelinePath("en", d, t));
        expect(prerenderPaths).not.toContain(pipelinePath("fr", d, t));
      }
    }
    expect(prerenderPaths).toContain(pipelinePath("en", "llmops", "startup"));
    expect(prerenderPaths).toContain(
      pipelinePath("en", "llmops", "enterprise"),
    );
  });

  it("prerenders no page for an unpublished stack", () => {
    for (const d of DISCIPLINES) {
      for (const t of TIERS.filter((t) => !INFRA_STACKS[d].includes(t))) {
        expect(prerenderPaths).not.toContain(infrastructurePath("en", d, t));
      }
      if (!INFRA_DISCIPLINES.includes(d)) {
        expect(prerenderPaths).not.toContain(infrastructurePath("en", d));
      }
    }
  });
});
