/**
 * Build-time catalogue loader. Reads catalog/ from disk, validates it, and
 * returns everything the pipeline pages render. Runs only in route loaders
 * during prerender; nothing here reaches the client bundle.
 *
 * Fails the build (throws) on: schema violations, unknown control ids,
 * missing entrypoints, broken `needs:` graphs, and unpinned actions.
 */
import { execFile } from "node:child_process";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { promisify } from "node:util";
import { parse } from "yaml";
import type { z } from "zod";
import { IDENTITY } from "../content/identity";
import { buildGraph, type WorkflowGraph } from "./graph";
import { highlight, languageOf } from "./highlight.server";
import { renderReadme, type RenderedReadme } from "./markdown.server";
import {
  DISCIPLINES,
  TIERS,
  disciplineFileSchema,
  pipelineFileSchema,
  tiersFileSchema,
  workflowSchema,
  type Discipline,
  type DisciplineFile,
  type PipelineFile,
  type Tier,
  type TiersFile,
} from "./schema";
import { unpinnedActions } from "./pinning";

const execFileAsync = promisify(execFile);

export const CATALOG_ROOT = path.resolve("catalog");
const PIPELINES_ROOT = path.join(CATALOG_ROOT, "pipelines");
const METADATA_FILES = new Set(["catalog.yaml", "README.md"]);

export interface CatalogFile {
  path: string;
  language: string | undefined;
  lines: number;
  html: string;
}

export interface Pipeline {
  meta: PipelineFile;
  readme: RenderedReadme;
  graphs: WorkflowGraph[];
  files: CatalogFile[];
  sourceUrl: string;
}

export interface Catalog {
  tiers: TiersFile["tiers"];
  disciplines: Record<Discipline, DisciplineFile>;
  pipelines: Record<Discipline, Record<Tier, Pipeline>>;
}

export async function readYaml<S extends z.ZodType>(file: string, schema: S): Promise<z.infer<S>> {
  const raw: unknown = parse(await readFile(file, "utf8"));
  const result = schema.safeParse(raw);
  if (!result.success) {
    const issues = result.error.issues.map((i) => `  - ${i.path.join(".") || "(root)"}: ${i.message}`).join("\n");
    throw new Error(`catalog: invalid ${path.relative(process.cwd(), file)}\n${issues}`);
  }
  return result.data;
}

/**
 * Files of an example as git sees them: tracked plus new untracked files,
 * minus anything ignored (.gitignore). Walking the directory instead would
 * publish whatever the build machine left there (caches, virtualenvs).
 */
async function listFiles(dir: string): Promise<string[]> {
  const { stdout } = await execFileAsync(
    "git",
    ["ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "."],
    { cwd: dir, maxBuffer: 16 * 1024 * 1024 },
  );
  const deleted = new Set(
    (await execFileAsync("git", ["ls-files", "-z", "--deleted", "--", "."], { cwd: dir })).stdout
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

/** Entry workflows plus every local reusable workflow they call, in order. */
function graphOrder(entrypoints: readonly string[], graphs: Map<string, WorkflowGraph>): WorkflowGraph[] {
  const ordered: WorkflowGraph[] = [];
  const seen = new Set<string>();
  const visit = (p: string) => {
    const graph = graphs.get(p);
    if (!graph || seen.has(p)) return;
    seen.add(p);
    ordered.push(graph);
    for (const job of graph.jobs) {
      if (job.calls?.startsWith("./")) visit(job.calls.slice(2));
    }
  };
  entrypoints.forEach(visit);
  return ordered;
}

/**
 * Files and workflow graphs of one example directory (a pipeline or a stack):
 * every file highlighted, every workflow pinned and parsed, every declared
 * entrypoint present. Shared by both catalogues so they apply the same rules.
 */
export async function loadExampleFiles(
  dir: string,
  entrypoints: readonly string[],
): Promise<{ graphs: WorkflowGraph[]; files: CatalogFile[] }> {
  const rel = path.relative(process.cwd(), dir);
  const files = await listFiles(dir);
  const graphs = new Map<string, WorkflowGraph>();
  const rendered: CatalogFile[] = [];
  for (const file of files) {
    const text = await readFile(path.join(dir, file), "utf8");
    if (file.startsWith(".github/workflows/")) {
      const unpinned = unpinnedActions(text);
      if (unpinned.length > 0) {
        throw new Error(`catalog: ${rel}/${file} has actions not pinned to a commit SHA: ${unpinned.join(", ")}`);
      }
      const workflow = workflowSchema.parse(parse(text));
      graphs.set(file, buildGraph(file, workflow));
    }
    const language = languageOf(file);
    rendered.push({ path: file, language, lines: text.split("\n").length, html: await highlight(text, language) });
  }

  for (const entry of entrypoints) {
    if (!graphs.has(entry)) throw new Error(`catalog: ${rel} entrypoint ${entry} not found`);
  }
  return { graphs: graphOrder(entrypoints, graphs), files: rendered };
}

/** Fails the build when an example names a control its discipline does not declare. */
export function checkControls(rel: string, discipline: DisciplineFile, controls: readonly string[]): void {
  const known = new Set(discipline.controls.map((c) => c.id));
  const unknown = controls.filter((c) => !known.has(c));
  if (unknown.length > 0) throw new Error(`catalog: ${rel} uses undeclared controls: ${unknown.join(", ")}`);
}

async function loadPipeline(discipline: DisciplineFile, tier: Tier): Promise<Pipeline> {
  const dir = path.join(PIPELINES_ROOT, discipline.id, tier);
  const rel = path.relative(process.cwd(), dir);
  const meta = await readYaml(path.join(dir, "catalog.yaml"), pipelineFileSchema);

  if (meta.discipline !== discipline.id || meta.tier !== tier || meta.id !== `${discipline.id}-${tier}`) {
    throw new Error(`catalog: ${rel}/catalog.yaml id/discipline/tier do not match its directory`);
  }
  checkControls(rel, discipline, meta.controls);
  const { graphs, files } = await loadExampleFiles(dir, meta.entrypoints);

  const repoPath = `catalog/pipelines/${discipline.id}/${tier}`;
  const readme = await renderReadme(
    await readFile(path.join(dir, "README.md"), "utf8"),
    `${IDENTITY.repo}/blob/main/${repoPath}`,
  );

  return {
    meta,
    readme,
    graphs,
    files,
    sourceUrl: `${IDENTITY.repo}/tree/main/${repoPath}`,
  };
}

async function load(): Promise<Catalog> {
  const { tiers } = await readYaml(path.join(CATALOG_ROOT, "tiers.yaml"), tiersFileSchema);
  if (tiers.map((t) => t.id).join() !== TIERS.join()) {
    throw new Error(`catalog: tiers.yaml must list ${TIERS.join(", ")} in that order`);
  }
  const disciplines = {} as Record<Discipline, DisciplineFile>;
  const pipelines = {} as Record<Discipline, Record<Tier, Pipeline>>;
  for (const id of DISCIPLINES) {
    const discipline = await readYaml(path.join(PIPELINES_ROOT, id, "discipline.yaml"), disciplineFileSchema);
    if (discipline.id !== id) throw new Error(`catalog: ${id}/discipline.yaml has id "${discipline.id}"`);
    disciplines[id] = discipline;
    pipelines[id] = {} as Record<Tier, Pipeline>;
    for (const tier of TIERS) pipelines[id][tier] = await loadPipeline(discipline, tier);
  }
  return { tiers, disciplines, pipelines };
}

let cached: Promise<Catalog> | undefined;
/** Loaded once per build and shared by every prerendered route. */
export function getCatalog(): Promise<Catalog> {
  cached ??= load();
  return cached;
}
