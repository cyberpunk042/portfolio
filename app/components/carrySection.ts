/**
 * Keeping the reader's place when the catalogue switcher opens another
 * example: the section being read is carried in the navigation's state, and
 * the new page scrolls to its counterpart instead of to the top.
 *
 * Section ids come from three places, and line up differently:
 * - fixed page sections ("overview", "graph", "inventory", "readme",
 *   "files"): the same on every example of a collection;
 * - README headings, slugged as GitHub does ("6-one-time-setup"): the
 *   READMEs share a numbered outline, with a few titles worded differently
 *   ("4-security-model" and "4-security-of-the-pipeline"), and one README
 *   follows an outline of its own;
 * - file groups and Terraform roots, named after their folder.
 */
import type { TocItem } from "./PageToc";

/** What the switcher carries: the section being read, and its group. */
export interface CarriedSection {
  id: string;
  /** Top-level entry of the contents list that holds `id`, if nested. */
  parent?: string;
}

/** Navigation state key; the value is a CarriedSection. */
export const CARRY_KEY = "carriedSection";

/** Words too common to say two headings are about the same thing. */
const STOP_WORDS = new Set([
  "a",
  "an",
  "and",
  "at",
  "for",
  "is",
  "it",
  "of",
  "on",
  "the",
  "this",
  "to",
  "who",
  "what",
  "when",
  "how",
]);

/**
 * "4-security-of-the-pipeline" → number "4", title "security-of-the-pipeline",
 * significant words ["security", "pipeline"].
 */
function parseHeading(id: string): {
  number?: string;
  title: string;
  words: string[];
} {
  const match = /^(\d+)-(.*)$/.exec(id);
  const title = match ? (match[2] ?? "") : id;
  const words = title
    .split("-")
    .filter((word) => word.length > 1 && !STOP_WORDS.has(word));
  return match?.[1] ? { number: match[1], title, words } : { title, words };
}

/**
 * The id on this page that best matches a section read on another example,
 * or null for "start at the top". In order:
 * 1. the same id;
 * 2. a README heading with the same number that shares a significant word
 *    ("4. Security model" and "4. Security of the pipeline"), so a README
 *    with an outline of its own is not matched on the number alone;
 * 3. a heading with the same title under another number;
 * 4. the group that held the section ("readme", "files", "inventory");
 * 5. nothing.
 */
export function resolveCarriedSection(
  items: readonly TocItem[],
  carried: CarriedSection,
): string | null {
  const all = items.flatMap((item) => [
    { id: item.id, parent: undefined as string | undefined },
    ...(item.children ?? []).map((child) => ({
      id: child.id,
      parent: item.id,
    })),
  ]);
  if (all.some((entry) => entry.id === carried.id)) return carried.id;

  const wanted = parseHeading(carried.id);
  const siblings = all.filter((entry) => entry.parent === carried.parent);
  if (wanted.number !== undefined) {
    const sameNumber = siblings.find((entry) => {
      const candidate = parseHeading(entry.id);
      return (
        candidate.number === wanted.number &&
        candidate.words.some((word) => wanted.words.includes(word))
      );
    });
    if (sameNumber) return sameNumber.id;
  }
  if (wanted.number !== undefined) {
    const sameTitle = siblings.find(
      (entry) => parseHeading(entry.id).title === wanted.title,
    );
    if (sameTitle) return sameTitle.id;
  }

  if (carried.parent && all.some((entry) => entry.id === carried.parent))
    return carried.parent;
  return null;
}

/**
 * The section the reader is on, as the contents list in the side rail marks
 * it (aria-current="location", set by PageToc's scroll tracking). Null above
 * the first section: the new page then opens at the top, as before.
 */
export function readCurrentSection(root: ParentNode): CarriedSection | null {
  const link = root.querySelector<HTMLAnchorElement>(
    'nav.page-toc a[aria-current="location"]',
  );
  const id = link?.hash.slice(1);
  if (!link || !id) return null;
  const parentLink = link
    .closest("ol")
    ?.closest("li")
    ?.querySelector<HTMLAnchorElement>(":scope > a");
  const parent = parentLink?.hash.slice(1);
  return parent
    ? { id: decodeURIComponent(id), parent: decodeURIComponent(parent) }
    : { id: decodeURIComponent(id) };
}
