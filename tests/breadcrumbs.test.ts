import { describe, expect, it } from "vitest";
import { breadcrumbsOf, breadcrumbTrail } from "../app/lib/breadcrumbs";

describe("breadcrumb trail", () => {
  it("starts at the localized home page and ends with the current page", () => {
    const trail = breadcrumbTrail(
      "fr",
      [{ label: "Pipelines", to: "/fr/pipelines" }],
      "MLOps",
    );
    expect(trail).toEqual([
      { label: "Accueil", to: "/fr" },
      { label: "Pipelines", to: "/fr/pipelines" },
      { label: "MLOps", to: null },
    ]);
  });

  it("reads a trail from loader data and rejects anything else", () => {
    const trail = breadcrumbTrail("en", [], "Projects");
    expect(breadcrumbsOf({ breadcrumbs: trail })).toEqual(trail);
    expect(breadcrumbsOf(undefined)).toBeNull();
    expect(breadcrumbsOf({ title: "no trail" })).toBeNull();
    expect(breadcrumbsOf({ breadcrumbs: [] })).toBeNull();
    expect(breadcrumbsOf({ breadcrumbs: [{ label: 1, to: "/" }] })).toBeNull();
  });
});
