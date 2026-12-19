/**
 * Where a README link should go on the site (UX-15).
 *
 * READMEs are written for GitHub, so their links are relative repository
 * paths ("./bootstrap/main.tf", "../scaleup/README.md#6-one-time-setup").
 * The site renders every example's README and files itself, so a link to one
 * of them stays on the site: another example's README becomes that page
 * (with the section anchor), a file becomes its entry in the page's Files
 * section. Anything the site does not render (design docs, for example)
 * keeps its GitHub URL. Pure and dependency-free so it can be unit-tested.
 */
import { fileAnchor } from "./files";
import { hasPipeline, hasStack, isDiscipline, isTier, type Discipline, type Tier } from "./ids";

export type Collection = "pipelines" | "infrastructure";

/** A file inside a published catalogue example. */
export interface ExampleFile {
  collection: Collection;
  discipline: Discipline;
  tier: Tier;
  /** Path inside the example directory, e.g. "bootstrap/main.tf". */
  file: string;
}

/** Repository directory of an example, e.g. "catalog/pipelines/devops/startup". */
export function exampleDir(e: Omit<ExampleFile, "file">): string {
  return `catalog/${e.collection}/${e.discipline}/${e.tier}`;
}

/**
 * The published example a repository path belongs to, or null when the site
 * has no page for it (outside the catalogue, or an unpublished example).
 */
export function exampleFileOf(repoPath: string): ExampleFile | null {
  const m = /^catalog\/(pipelines|infrastructure)\/([^/]+)\/([^/]+)\/(.+)$/.exec(repoPath);
  if (!m) return null;
  const [, collection, discipline, tier, file] = m;
  if (!isDiscipline(discipline) || !isTier(tier) || !file) return null;
  if (collection === "pipelines" && !hasPipeline(discipline, tier)) return null;
  if (collection === "infrastructure" && !hasStack(discipline, tier)) return null;
  return { collection: collection as Collection, discipline, tier, file };
}

/**
 * Fragment of the target on its page: a README's own section anchor (none
 * means the top of the page), or the file's entry in the Files section.
 */
export function targetFragment(target: ExampleFile, fragment: string): string {
  if (target.file === "README.md") return fragment;
  return `#${fileAnchor(target.file)}`;
}

/** Same example (and so the same page) as the README being rendered? */
export function sameExample(target: ExampleFile, readmeDir: string): boolean {
  return exampleDir(target) === readmeDir;
}
