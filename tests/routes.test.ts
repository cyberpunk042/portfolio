import { describe, expect, it } from "vitest";
import {
  localeFromPathname,
  pagePath,
  prerenderPaths,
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
  ] as const)("switches %s to %s → %s", (from, to, expected) => {
    expect(switchLocalePath(from, to)).toBe(expected);
  });

  it("prerenders every page and project in both locales, without duplicates", () => {
    expect(new Set(prerenderPaths).size).toBe(prerenderPaths.length);
    expect(prerenderPaths).toHaveLength(2 * (5 + PROJECT_SLUGS.length));
  });
});
