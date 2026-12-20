/**
 * Which files each catalogue example shows, and where each file's highlighted
 * code is published (docs/catalog/file-delivery-design.md).
 *
 * Plain Node on purpose, like routes.manifest.ts: the build config loads it to
 * list the code fragments to prerender, and the catalogue loader uses the
 * same listing, so a page can never show a file whose fragment was not built.
 */
import { execFile } from "node:child_process";
import path from "node:path";
import { promisify } from "node:util";
import { fileAnchor } from "./files.ts";
import {
  DISCIPLINES,
  INFRA_DISCIPLINES,
  INFRA_STACKS,
  PIPELINES,
  type Discipline,
  type Tier,
} from "./ids.ts";
import {
  infrastructurePath,
  pipelinePath,
} from "../routes.manifest.ts";

const execFileAsync = promisify(execFile);

export type Collection = "pipelines" | "infrastructure";

/**
 * Files of an example the site does not list: they are the page itself, or,
 * for TUTORIAL.md, the stack's tutorial page.
 */
const METADATA_FILES = new Set(["catalog.yaml", "README.md", "TUTORIAL.md"]);

/** Directory of one example, relative to the repository root. */
export function exampleDir(
  collection: Collection,
  discipline: Discipline,
  tier: Tier,
): string {
  return path.join("catalog", collection, discipline, tier);
}

/**
 * Files of an example as git sees them: tracked plus new untracked files,
 * minus anything ignored (.gitignore). Walking the directory instead would
 * publish whatever the build machine left there (caches, virtualenvs).
 * Workflows first, then everything else alphabetically.
 */
export async function listExampleFiles(dir: string): Promise<string[]> {
  const { stdout } = await execFileAsync(
    "git",
    ["ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "."],
    { cwd: dir, maxBuffer: 16 * 1024 * 1024 },
  );
  const deleted = new Set(
    (
      await execFileAsync("git", ["ls-files", "-z", "--deleted", "--", "."], {
        cwd: dir,
      })
    ).stdout
      .split("\0")
      .filter(Boolean),
  );
  return [...new Set(stdout.split("\0").filter(Boolean))]
    .filter((rel) => !deleted.has(rel) && !METADATA_FILES.has(rel))
    .sort((a, b) => {
      const wa = a.startsWith(".github/workflows/") ? 0 : 1;
      const wb = b.startsWith(".github/workflows/") ? 0 : 1;
      return wa - wb || a.localeCompare(b);
    });
}

/** First segment of every fragment path (the resource route in routes.ts). */
export const FRAGMENT_ROOT = "catalog-files";

/**
 * App-relative path of a file's code fragment, the same in every locale:
 * /catalog-files/<collection>/<discipline>/<tier>/<file anchor>.html
 *
 * Named after the file's anchor (`fileAnchor`), not its path. The Pages
 * artifact leaves out every path segment that starts with a dot
 * (actions/upload-pages-artifact: --exclude=.github --exclude=.[^/]*), so a
 * fragment at .github/workflows/ci.yml.html would never be deployed. The
 * anchor has no dot segment and no character to encode, and verify-build
 * already requires it to be unique on its page.
 */
export function fragmentPath(
  collection: Collection,
  discipline: Discipline,
  tier: Tier,
  file: string,
): string {
  return `/${FRAGMENT_ROOT}/${collection}/${discipline}/${tier}/${fileAnchor(file)}.html`;
}

/** Every published example, pipelines first. */
export function examples(): {
  collection: Collection;
  discipline: Discipline;
  tier: Tier;
}[] {
  return [
    ...DISCIPLINES.flatMap((discipline) =>
      PIPELINES[discipline].map((tier) => ({
        collection: "pipelines" as const,
        discipline,
        tier,
      })),
    ),
    ...INFRA_DISCIPLINES.flatMap((discipline) =>
      INFRA_STACKS[discipline].map((tier) => ({
        collection: "infrastructure" as const,
        discipline,
        tier,
      })),
    ),
  ];
}

/** Fragment path of every file of every example, for the prerender list. */
export async function fragmentPaths(): Promise<string[]> {
  const all: string[] = [];
  for (const { collection, discipline, tier } of examples()) {
    const files = await listExampleFiles(
      exampleDir(collection, discipline, tier),
    );
    for (const file of files)
      all.push(fragmentPath(collection, discipline, tier, file));
  }
  return all;
}

/**
 * File count per catalogue page (both locales), for the page budget in
 * verify-build: the explain links scale with the file count, so the HTML
 * budget grows with it. Keyed by the app-relative page path.
 */
export async function exampleFileCounts(): Promise<Map<string, number>> {
  const counts = new Map<string, number>();
  for (const { collection, discipline, tier } of examples()) {
    const files = await listExampleFiles(
      exampleDir(collection, discipline, tier),
    );
    for (const locale of ["en", "fr"] as const) {
      const page =
        collection === "pipelines"
          ? pipelinePath(locale, discipline, tier)
          : infrastructurePath(locale, discipline, tier);
      counts.set(page, files.length);
    }
  }
  return counts;
}
