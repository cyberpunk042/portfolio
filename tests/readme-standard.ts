/**
 * The README standard of docs/content/clarity-audit.md §5, as checks.
 *
 * Every catalogue README must open, before its first numbered section, with
 * five blocks that answer what / why / how, a reading guide and a glossary,
 * and must not use an acronym that the page never spells out.
 */

/** The opening blocks, in the order a reader meets them. */
export const OPENING_MARKERS = [
  "**What this is.**",
  "**The problem it solves.**",
  "**How it works**",
  "**What you need:**",
  "**What you get:**",
  "### How to read this page",
  "### Words used on this page",
] as const;

/**
 * Acronyms a general technical reader is expected to know. Anything else
 * must be defined on the page.
 */
export const ACCEPTED_ACRONYMS = new Set([
  "HTTP",
  "HTTPS",
  "URL",
  "URLs",
  "YAML",
  "JSON",
  "README",
  "TUTORIAL", // TUTORIAL.md, a file name like README.md
  "SHA",
  "API",
  "APIs",
  "ID",
  "IDs",
  "CPU",
  "GPU",
  "GB",
  "OK",
  "EN",
  "FR",
  "UI",
  "SQL",
  "DNS",
  "IP",
]);

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

/** Markers that are missing, or present but after the first `## ` section. */
export function openingProblems(source: string): string[] {
  const firstSection = source.search(/^## /m);
  const opening = firstSection === -1 ? source : source.slice(0, firstSection);
  const problems: string[] = [];
  let previous = -1;
  for (const marker of OPENING_MARKERS) {
    const at = opening.indexOf(marker);
    if (at === -1) {
      problems.push(`missing before the first section: ${marker}`);
    } else if (at < previous) {
      problems.push(`out of order: ${marker}`);
    } else {
      previous = at;
    }
  }
  return problems;
}

/** Number of numbered steps in the "How it works" list. */
export function howItWorksSteps(source: string): number {
  const start = source.indexOf("**How it works**");
  if (start === -1) return 0;
  const rest = source.slice(start);
  const end = rest.indexOf("**What you need:**");
  const block = end === -1 ? rest : rest.slice(0, end);
  return (block.match(/^\d+\. /gm) ?? []).length;
}

/** The first column of the "Words used on this page" table. */
export function glossaryTerms(source: string): string {
  const match = /### Words used on this page\n\n((?:\|.*\n)+)/.exec(source);
  const table = match?.[1];
  if (table === undefined) return "";
  return table
    .split("\n")
    .filter((line) => line.startsWith("|") && !line.startsWith("|---"))
    .slice(1) // header row
    .map((line) => line.split("|")[1] ?? "")
    .join(" ");
}

/**
 * Acronyms used in prose that the page never defines. Code (fenced and
 * inline) is ignored. An acronym counts as defined when it is in the
 * glossary's Term column, when it is followed by its expansion ("IAM (…"),
 * or when it is written in brackets after one ("… (IAM)").
 */
export function undefinedAcronyms(source: string): string[] {
  const prose = source.replace(/```[\s\S]*?```/g, "").replace(/`[^`\n]*`/g, "");
  const terms = glossaryTerms(source);
  const found = new Set(prose.match(/\b[A-Z][A-Z0-9]+[a-z]?s?\b/g) ?? []);
  return [...found]
    .filter((acronym) => !ACCEPTED_ACRONYMS.has(acronym))
    .filter((acronym) => {
      const a = escape(acronym);
      return !(
        new RegExp(`\\b${a}\\b`).test(terms) ||
        new RegExp(`\\b${a}\\b \\((?!\\s*[A-Z]{2,}\\b)`).test(prose) ||
        new RegExp(`\\(\\s*${a}\\s*\\)`).test(prose)
      );
    })
    .sort();
}
