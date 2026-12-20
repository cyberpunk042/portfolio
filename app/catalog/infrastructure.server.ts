/**
 * Build-time loader for the infrastructure-as-code catalogue
 * (catalog/infrastructure/<discipline>/<tier>/). Same rules as the pipeline
 * catalogue (schema, controls, pinned actions, entrypoints), plus:
 *
 *   - the stacks on disk are exactly INFRA_STACKS (ids.ts), which drives the
 *     routes, so a stack can neither be unpublished nor 404;
 *   - each stack names a published pipeline, the one that deploys to it;
 *   - `roots` in catalog.yaml are exactly the directories declaring a state
 *     backend, so the resource inventory cannot miss one;
 *   - every local module a root calls exists and parses.
 */
import { readdir, readFile, stat } from "node:fs/promises";
import path from "node:path";
import { IDENTITY } from "../content/identity";
import { checkControls, CATALOG_ROOT, getCatalog, loadExampleFiles, readYaml, type CatalogFile } from "./catalog.server";
import type { WorkflowGraph } from "./graph";
import { DISCIPLINES, INFRA_STACKS, TIERS, type Discipline, type Tier } from "./ids";
import { readmeContext, renderReadme, type RenderedReadme } from "./markdown.server";
import { disciplineFileSchema, stackFileSchema, type DisciplineFile, type StackFile } from "./schema";
import { countByType, isLocalSource, parseTerraformFile, type TerraformBlock } from "./terraform";

const INFRA_ROOT = path.join(CATALOG_ROOT, "infrastructure");

export interface ResourceCount {
  type: string;
  count: number;
}

/** A module call and, for a local module, what it declares (recursively). */
export interface ModuleNode {
  name: string;
  source: string;
  /** Stack-relative directory of a local module; null for a remote source. */
  dir: string | null;
  resources: ResourceCount[];
  dataSources: number;
  modules: ModuleNode[];
  /** Resource blocks here and in every module below. */
  total: number;
}

export interface RootInventory {
  path: string;
  resources: ResourceCount[];
  dataSources: number;
  modules: ModuleNode[];
  total: number;
}

export interface Stack {
  meta: StackFile;
  readme: RenderedReadme;
  /** TUTORIAL.md: setting up this stack and its pipeline, step by step. */
  tutorial: RenderedReadme;
  graphs: WorkflowGraph[];
  files: CatalogFile[];
  inventory: RootInventory[];
  sourceUrl: string;
}

export interface Infrastructure {
  disciplines: Partial<Record<Discipline, DisciplineFile>>;
  stacks: Partial<Record<Discipline, Partial<Record<Tier, Stack>>>>;
}

/** Parsed `.tf` files of one directory (not its subdirectories), from the git-listed set. */
function tfFilesIn(dir: string, listed: ReadonlySet<string>): string[] {
  return [...listed].filter((f) => path.posix.dirname(f) === dir && f.endsWith(".tf")).sort();
}

async function parseDir(stackDir: string, dir: string, listed: ReadonlySet<string>) {
  const files = tfFilesIn(dir, listed);
  if (files.length === 0) throw new Error(`catalog: ${path.relative(process.cwd(), path.join(stackDir, dir))} has no .tf files`);
  const blocks: TerraformBlock[] = [];
  let backend = false;
  for (const f of files) {
    const parsed = parseTerraformFile(await readFile(path.join(stackDir, f), "utf8"), f);
    blocks.push(...parsed.blocks);
    backend ||= parsed.backend;
  }
  return { blocks, backend };
}

async function inventoryOf(
  stackDir: string,
  dir: string,
  listed: ReadonlySet<string>,
  chain: readonly string[],
): Promise<Omit<RootInventory, "path">> {
  if (chain.includes(dir)) throw new Error(`catalog: module cycle ${[...chain, dir].join(" → ")}`);
  const { blocks } = await parseDir(stackDir, dir, listed);
  const modules: ModuleNode[] = [];
  for (const call of blocks.filter((b) => b.kind === "module")) {
    if (call.source === undefined) throw new Error(`catalog: ${dir}: module "${call.name}" has no source`);
    if (!isLocalSource(call.source)) {
      modules.push({ name: call.name, source: call.source, dir: null, resources: [], dataSources: 0, modules: [], total: 0 });
      continue;
    }
    const target = path.posix.normalize(path.posix.join(dir, call.source));
    if (target.startsWith("..")) throw new Error(`catalog: ${dir}: module "${call.name}" leaves the stack (${call.source})`);
    const child = await inventoryOf(stackDir, target, listed, [...chain, dir]);
    modules.push({ name: call.name, source: call.source, dir: target, ...child });
  }
  const resources = countByType(blocks.filter((b) => b.kind === "resource"));
  const own = resources.reduce((n, r) => n + r.count, 0);
  return {
    resources,
    dataSources: blocks.filter((b) => b.kind === "data").length,
    modules,
    total: own + modules.reduce((n, m) => n + m.total, 0),
  };
}

/** Directories (stack-relative) with a .tf file declaring a backend. */
async function backendDirs(stackDir: string, listed: ReadonlySet<string>): Promise<string[]> {
  const dirs = new Set([...listed].filter((f) => f.endsWith(".tf")).map((f) => path.posix.dirname(f)));
  const roots: string[] = [];
  for (const dir of [...dirs].sort()) {
    if ((await parseDir(stackDir, dir, listed)).backend) roots.push(dir);
  }
  return roots;
}

async function loadStack(discipline: DisciplineFile, tier: Tier): Promise<Stack> {
  const dir = path.join(INFRA_ROOT, discipline.id, tier);
  const rel = path.relative(process.cwd(), dir);
  const meta = await readYaml(path.join(dir, "catalog.yaml"), stackFileSchema);

  if (meta.discipline !== discipline.id || meta.tier !== tier || meta.id !== `${discipline.id}-${tier}`) {
    throw new Error(`catalog: ${rel}/catalog.yaml id/discipline/tier do not match its directory`);
  }
  const pipelines = (await getCatalog()).pipelines;
  const [pDiscipline, pTier] = meta.pipeline.split("-") as [Discipline, Tier];
  if (!(pDiscipline in pipelines) || !TIERS.includes(pTier) || pipelines[pDiscipline][pTier] === undefined) {
    throw new Error(`catalog: ${rel} names an unknown or unpublished pipeline "${meta.pipeline}"`);
  }
  checkControls(rel, discipline, meta.controls);

  const { graphs, files } = await loadExampleFiles(dir, meta.entrypoints);
  const listed = new Set(files.map((f) => f.path));

  const declared = [...meta.roots].sort();
  const found = await backendDirs(dir, listed);
  if (declared.join() !== found.join()) {
    throw new Error(
      `catalog: ${rel}/catalog.yaml roots [${declared.join(", ")}] differ from the directories declaring a backend [${found.join(", ")}]`,
    );
  }
  const inventory: RootInventory[] = [];
  for (const root of meta.roots) inventory.push({ path: root, ...(await inventoryOf(dir, root, listed, [])) });

  const repoPath = `catalog/infrastructure/${discipline.id}/${tier}`;
  return {
    meta,
    readme: await renderReadme(await readFile(path.join(dir, "README.md"), "utf8"), readmeContext(repoPath, files)),
    tutorial: await renderReadme(
      await readFile(path.join(dir, "TUTORIAL.md"), "utf8"),
      readmeContext(repoPath, files, "TUTORIAL.md"),
    ),
    graphs,
    files,
    inventory,
    sourceUrl: `${IDENTITY.repo}/tree/main/${repoPath}`,
  };
}

async function isDir(p: string): Promise<boolean> {
  return stat(p).then(
    (s) => s.isDirectory(),
    () => false,
  );
}

async function load(): Promise<Infrastructure> {
  const disciplines: Infrastructure["disciplines"] = {};
  const stacks: Infrastructure["stacks"] = {};
  for (const id of DISCIPLINES) {
    const dir = path.join(INFRA_ROOT, id);
    const onDisk = (await isDir(dir))
      ? (await readdir(dir, { withFileTypes: true })).filter((e) => e.isDirectory()).map((e) => e.name)
      : [];
    const published = INFRA_STACKS[id];
    const expected = TIERS.filter((t) => published.includes(t));
    if (onDisk.sort().join() !== [...expected].sort().join()) {
      throw new Error(
        `catalog: catalog/infrastructure/${id} has stacks [${onDisk.join(", ")}] but INFRA_STACKS (app/catalog/ids.ts) lists [${expected.join(", ")}]`,
      );
    }
    if (expected.length === 0) continue;
    const discipline = await readYaml(path.join(dir, "discipline.yaml"), disciplineFileSchema);
    if (discipline.id !== id) throw new Error(`catalog: infrastructure/${id}/discipline.yaml has id "${discipline.id}"`);
    disciplines[id] = discipline;
    const byTier: Partial<Record<Tier, Stack>> = {};
    for (const tier of expected) byTier[tier] = await loadStack(discipline, tier);
    stacks[id] = byTier;
  }
  return { disciplines, stacks };
}

let cached: Promise<Infrastructure> | undefined;
/** Loaded once per build and shared by every prerendered route. */
export function getInfrastructure(): Promise<Infrastructure> {
  cached ??= load();
  return cached;
}
