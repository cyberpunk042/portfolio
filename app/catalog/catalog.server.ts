/**
 * Build-time catalogue loader. Reads catalog/ from disk, validates it, and
 * returns everything the pipeline pages render. Runs only in route loaders
 * during prerender; nothing here reaches the client bundle.
 *
 * Fails the build (throws) on: schema violations, unknown control ids,
 * missing entrypoints, broken `needs:` graphs, unpinned actions, and
 * pipeline directories that differ from PIPELINES (ids.ts).
 */
import { readdir, readFile } from "node:fs/promises";
import path from "node:path";
import { parse } from "yaml";
import type { z } from "zod";
import { IDENTITY } from "../content/identity";
import { listExampleFiles } from "./example-files";
import { buildGraph, type WorkflowGraph } from "./graph";
import { highlight, languageOf } from "./highlight.server";
import { PIPELINES } from "./ids";
import { readmeContext, renderReadme, type RenderedReadme } from "./markdown.server";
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

export const CATALOG_ROOT = path.resolve("catalog");
const PIPELINES_ROOT = path.join(CATALOG_ROOT, "pipelines");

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
  /** Published pipelines only: PIPELINES (ids.ts) lists which. */
  pipelines: Record<Discipline, Partial<Record<Tier, Pipeline>>>;
}

/** A published pipeline; throws on one that PIPELINES does not list. */
export function requirePipeline(catalog: Catalog, discipline: Discipline, tier: Tier): Pipeline {
  const pipeline = catalog.pipelines[discipline][tier];
  if (pipeline === undefined) throw new Error(`catalog: no published pipeline ${discipline}/${tier}`);
  return pipeline;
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
  const files = await listExampleFiles(dir);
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
  const readme = await renderReadme(await readFile(path.join(dir, "README.md"), "utf8"), readmeContext(repoPath, files));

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
  const pipelines = {} as Catalog["pipelines"];
  for (const id of DISCIPLINES) {
    const dir = path.join(PIPELINES_ROOT, id);
    const discipline = await readYaml(path.join(dir, "discipline.yaml"), disciplineFileSchema);
    if (discipline.id !== id) throw new Error(`catalog: ${id}/discipline.yaml has id "${discipline.id}"`);
    disciplines[id] = discipline;
    const onDisk = (await readdir(dir, { withFileTypes: true })).filter((e) => e.isDirectory()).map((e) => e.name);
    const published = TIERS.filter((t) => PIPELINES[id].includes(t));
    if (onDisk.sort().join() !== [...published].sort().join()) {
      throw new Error(
        `catalog: catalog/pipelines/${id} has pipelines [${onDisk.join(", ")}] but PIPELINES (app/catalog/ids.ts) lists [${published.join(", ")}]`,
      );
    }
    pipelines[id] = {};
    for (const tier of published) pipelines[id][tier] = await loadPipeline(discipline, tier);
  }
  return { tiers, disciplines, pipelines };
}

let cached: Promise<Catalog> | undefined;
/** Loaded once per build and shared by every prerendered route. */
export function getCatalog(): Promise<Catalog> {
  cached ??= load();
  return cached;
}
