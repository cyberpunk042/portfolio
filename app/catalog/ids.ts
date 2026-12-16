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
