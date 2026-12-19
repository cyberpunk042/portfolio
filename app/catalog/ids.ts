/**
 * Catalogue identifiers. Dependency-free on purpose: imported by the route
 * manifest, which runs in Node (build config) and in the browser (navigation).
 */
export const DISCIPLINES = ["devops", "devsecops", "mlops"] as const;
export const TIERS = ["startup", "scaleup", "enterprise"] as const;
export type Discipline = (typeof DISCIPLINES)[number];
export type Tier = (typeof TIERS)[number];

export function isDiscipline(value: string | undefined): value is Discipline {
  return (DISCIPLINES as readonly string[]).includes(value ?? "");
}
export function isTier(value: string | undefined): value is Tier {
  return (TIERS as readonly string[]).includes(value ?? "");
}

/**
 * Infrastructure stacks published so far, per discipline (docs/catalog/
 * iac-design.md §3). Listed here, not discovered, because the route manifest
 * needs it in the browser; the build fails if this list and catalog/
 * infrastructure/ disagree (catalog.server.ts), so it cannot drift.
 */
export const INFRA_STACKS: Readonly<Record<Discipline, readonly Tier[]>> = {
  devops: ["startup", "scaleup", "enterprise"],
  devsecops: ["startup", "scaleup", "enterprise"],
  mlops: ["startup", "scaleup", "enterprise"],
};

/** Disciplines with at least one published stack, in catalogue order. */
export const INFRA_DISCIPLINES: readonly Discipline[] = DISCIPLINES.filter(
  (d) => INFRA_STACKS[d].length > 0,
);

export function hasStack(discipline: Discipline, tier: Tier): boolean {
  return INFRA_STACKS[discipline].includes(tier);
}

/** Providers a stack runs on, and their names as people write them. */
export const CLOUDS = ["aws", "gcp", "azure", "github"] as const;
export type Cloud = (typeof CLOUDS)[number];
export const CLOUD_NAMES: Record<Cloud, string> = {
  aws: "AWS",
  gcp: "Google Cloud",
  azure: "Azure",
  github: "GitHub",
};
