/**
 * Workflow → job graph. Pure and client-safe: the loader computes the graph at
 * build time and the <PipelineGraph> component only lays it out.
 */
import type { Workflow } from "./schema";

export interface JobNode {
  id: string;
  label: string;
  needs: string[];
  /** Longest-path depth from a root job: the column it is drawn in. */
  level: number;
  /** "reusable" when the job calls another workflow. */
  kind: "job" | "reusable";
  /** Target of `uses:` for reusable jobs (e.g. "./.github/workflows/_deploy.yml"). */
  calls?: string;
  conditional: boolean;
  environment?: string;
  matrix: boolean;
  steps: number;
}

export interface WorkflowGraph {
  name: string;
  path: string;
  triggers: string[];
  jobs: JobNode[];
  levels: number;
}

/** "CodeQL (${{ matrix.language }})" → "CodeQL (‹language›)". */
export function cleanLabel(label: string): string {
  return label.replace(/\$\{\{\s*([^}]*?)\s*\}\}/g, (_m, expr: string) => `‹${expr.split(".").pop() ?? expr}›`);
}

function asArray(value: string | string[] | undefined): string[] {
  if (value === undefined) return [];
  return Array.isArray(value) ? value : [value];
}

/** Trigger names from the polymorphic `on:` key (string, list or map). */
export function triggersOf(on: unknown): string[] {
  if (typeof on === "string") return [on];
  if (Array.isArray(on)) return on.filter((t): t is string => typeof t === "string");
  if (on && typeof on === "object") return Object.keys(on);
  return [];
}

export function buildGraph(path: string, workflow: Workflow): WorkflowGraph {
  const entries = Object.entries(workflow.jobs);
  const ids = new Set(entries.map(([id]) => id));
  const needsOf = new Map(entries.map(([id, job]) => [id, asArray(job.needs)]));

  for (const [id, needs] of needsOf) {
    for (const dep of needs) {
      if (!ids.has(dep)) throw new Error(`${path}: job "${id}" needs unknown job "${dep}"`);
    }
  }

  const level = new Map<string, number>();
  const visiting = new Set<string>();
  const depth = (id: string): number => {
    const known = level.get(id);
    if (known !== undefined) return known;
    if (visiting.has(id)) throw new Error(`${path}: dependency cycle at job "${id}"`);
    visiting.add(id);
    const deps = needsOf.get(id) ?? [];
    const d = deps.length === 0 ? 0 : 1 + Math.max(...deps.map(depth));
    visiting.delete(id);
    level.set(id, d);
    return d;
  };

  const jobs: JobNode[] = entries.map(([id, job]) => {
    const env = typeof job.environment === "string" ? job.environment : job.environment?.name;
    const strategy = job.strategy as { matrix?: unknown } | undefined;
    return {
      id,
      label: cleanLabel(job.name ?? id),
      needs: needsOf.get(id) ?? [],
      level: depth(id),
      kind: job.uses ? "reusable" : "job",
      ...(job.uses ? { calls: job.uses } : {}),
      conditional: job.if !== undefined,
      ...(env ? { environment: env } : {}),
      matrix: Boolean(strategy?.matrix),
      steps: job.steps?.length ?? 0,
    };
  });

  return {
    name: workflow.name ?? path,
    path,
    triggers: triggersOf(workflow.on),
    jobs,
    levels: jobs.length === 0 ? 0 : Math.max(...jobs.map((j) => j.level)) + 1,
  };
}
