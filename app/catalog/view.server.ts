/**
 * Locale-resolved, serialisable views of the catalogue for route loaders.
 * Loaders return only what each page renders.
 */
import { IDENTITY } from "../content/identity";
import type { Locale } from "../content/types";
import { getCatalog, requirePipeline, type CatalogFile, type Pipeline } from "./catalog.server";
import { fragmentPath, type Collection } from "./example-files";
import { CLOUD_NAMES, hasPipeline, hasStack, INFRA_DISCIPLINES, INFRA_STACKS, PIPELINES } from "./ids";
import { getInfrastructure, type Stack } from "./infrastructure.server";
import { DISCIPLINES, TIERS, type Discipline, type Localized, type Tier } from "./schema";

const pick = (value: Localized, locale: Locale) => value[locale];

/** A file of an example as its page lists it. */
export interface FileView {
  path: string;
  language: string | undefined;
  lines: number;
  /** App-relative URL of its highlighted code, fetched when opened. */
  fragment: string;
  /** The file on GitHub: without JavaScript, and if the fragment fails. */
  source: string;
  /**
   * True when the path is too long to share the summary row with the
   * explain buttons and the filetype · lines meta. Such cards stack the
   * meta onto its own line instead of wrapping mid-token (app.css).
   */
  longPath: boolean;
}

/**
 * The page carries each file's description, not its code: the code is a
 * static fragment, fetched when the reader opens the file
 * (docs/catalog/file-delivery-design.md §6.3).
 */
/**
 * Paths at or beyond this length cannot share the summary row with the
 * explain buttons and the filetype · lines meta (app.css `.file--long`).
 * The longest published path is 63 chars (the modules' tftest.hcl files);
 * 56 gives those cards the stacked layout while every shorter path keeps
 * the single row.
 */
const LONG_PATH_CHARS = 56;

function fileViews(collection: Collection, discipline: Discipline, tier: Tier, files: readonly CatalogFile[]): FileView[] {
  return files.map((f) => ({
    path: f.path,
    language: f.language,
    lines: f.lines,
    fragment: fragmentPath(collection, discipline, tier, f.path),
    source: `${IDENTITY.repo}/blob/main/catalog/${collection}/${discipline}/${tier}/${f.path}`,
    longPath: f.path.length >= LONG_PATH_CHARS,
  }));
}

export interface TierView {
  id: Tier;
  /** Language-neutral size range, e.g. "15–150" (engineers). */
  headcount: string;
  label: string;
  team: string;
  summary: string;
}

export interface PipelineCardView {
  discipline: Discipline;
  tier: Tier;
  title: string;
  /** The problem it solves, and for whom: read before the summary. */
  why: string;
  summary: string;
  stack: string[];
  controls: number;
  workflows: number;
  jobs: number;
}

function card(p: Pipeline, locale: Locale): PipelineCardView {
  return {
    discipline: p.meta.discipline,
    tier: p.meta.tier,
    title: pick(p.meta.title, locale),
    why: pick(p.meta.why, locale),
    summary: pick(p.meta.summary, locale),
    stack: p.meta.stack,
    controls: p.meta.controls.length,
    workflows: p.graphs.length,
    jobs: p.graphs.reduce((n, g) => n + g.jobs.length, 0),
  };
}

async function tiersView(locale: Locale): Promise<TierView[]> {
  const { tiers } = await getCatalog();
  return tiers.map((t) => ({ id: t.id, headcount: t.headcount, label: pick(t.label, locale), team: pick(t.team, locale), summary: pick(t.summary, locale) }));
}

export async function catalogIndexView(locale: Locale) {
  const catalog = await getCatalog();
  return {
    tiers: await tiersView(locale),
    disciplines: DISCIPLINES.map((d) => ({
      id: d,
      title: pick(catalog.disciplines[d].title, locale),
      summary: pick(catalog.disciplines[d].summary, locale),
      pipelines: PIPELINES[d].map((t) => card(requirePipeline(catalog, d, t), locale)),
      /** True while some of the discipline's tiers are still to come. */
      partial: PIPELINES[d].length < TIERS.length,
    })),
  };
}

export async function disciplineView(discipline: Discipline, locale: Locale) {
  const catalog = await getCatalog();
  const d = catalog.disciplines[discipline];
  const published = PIPELINES[discipline];
  const pipelines = published.map((t) => requirePipeline(catalog, discipline, t));
  return {
    id: discipline,
    title: pick(d.title, locale),
    summary: pick(d.summary, locale),
    /** Only the published tiers: an unpublished one has no column. */
    tiers: (await tiersView(locale)).filter((t) => published.includes(t.id)),
    partial: published.length < TIERS.length,
    pipelines: pipelines.map((p) => card(p, locale)),
    controls: d.controls
      .map((c) => ({
        id: c.id,
        label: pick(c.label, locale),
        tiers: pipelines.filter((p) => p.meta.controls.includes(c.id)).map((p) => p.meta.tier),
      }))
      // A control no published tier has yet would be an empty row.
      .filter((c) => c.tiers.length > 0),
  };
}

export async function pipelineView(discipline: Discipline, tier: Tier, locale: Locale) {
  const catalog = await getCatalog();
  const p = requirePipeline(catalog, discipline, tier);
  const d = catalog.disciplines[discipline];
  const tiers = await tiersView(locale);
  const published = tiers.filter((t) => hasPipeline(discipline, t.id));
  const index = published.findIndex((t) => t.id === tier);
  const labels = new Map(d.controls.map((c) => [c.id, pick(c.label, locale)]));
  return {
    discipline: { id: discipline, title: pick(d.title, locale) },
    /** Every discipline and tier, for the catalogue switcher (UX-2). */
    switcher: {
      disciplines: DISCIPLINES.map((id) => ({ id, title: pick(catalog.disciplines[id].title, locale) })),
      tiers: tiers.map((t) => ({ id: t.id, label: t.label, headcount: t.headcount })),
      available: DISCIPLINES.flatMap((id) => PIPELINES[id].map((t) => `${id}/${t}`)),
    },
    tier: tiers.find((t) => t.id === tier) as TierView,
    previousTier: index > 0 ? (published[index - 1] ?? null) : null,
    nextTier: index < published.length - 1 ? (published[index + 1] ?? null) : null,
    title: pick(p.meta.title, locale),
    summary: pick(p.meta.summary, locale),
    status: p.meta.status,
    evidence: p.meta.evidence ?? null,
    stack: p.meta.stack,
    controls: p.meta.controls.map((c) => labels.get(c) ?? c),
    graphs: p.graphs,
    readme: { html: p.readme.html[locale], headings: p.readme.headings },
    files: fileViews("pipelines", discipline, tier, p.files),
    sourceUrl: p.sourceUrl,
    /** True when the infrastructure this pipeline deploys to is published. */
    hasInfrastructure: hasStack(discipline, tier),
  };
}

/* ------------------------------------------------------------------------ */
/* Infrastructure catalogue                                                  */
/* ------------------------------------------------------------------------ */

export interface StackCardView {
  discipline: Discipline;
  tier: Tier;
  title: string;
  /** The problem it solves, and for whom: read before the summary. */
  why: string;
  summary: string;
  /** Where it runs, by name: ["Google Cloud"], ["AWS", "GitHub"]. */
  clouds: string[];
  stack: string[];
  controls: number;
  roots: number;
  resources: number;
}

function stackCard(s: Stack, locale: Locale): StackCardView {
  return {
    discipline: s.meta.discipline,
    tier: s.meta.tier,
    title: pick(s.meta.title, locale),
    why: pick(s.meta.why, locale),
    summary: pick(s.meta.summary, locale),
    clouds: s.meta.clouds.map((c) => CLOUD_NAMES[c]),
    stack: s.meta.stack,
    controls: s.meta.controls.length,
    roots: s.inventory.length,
    resources: s.inventory.reduce((n, r) => n + r.total, 0),
  };
}

/** Every discipline and tier, with which stacks exist, for the switcher. */
async function infraSwitcher(locale: Locale) {
  const catalog = await getCatalog();
  const tiers = await tiersView(locale);
  return {
    disciplines: DISCIPLINES.map((id) => ({ id, title: pick(catalog.disciplines[id].title, locale) })),
    tiers: tiers.map((t) => ({ id: t.id, label: t.label, headcount: t.headcount })),
    available: DISCIPLINES.flatMap((d) => INFRA_STACKS[d].map((t) => `${d}/${t}`)),
  };
}

function requireStack<T>(value: T | undefined, what: string): T {
  if (value === undefined) throw new Error(`catalog: no published ${what}`);
  return value;
}

export async function infraIndexView(locale: Locale) {
  const catalog = await getCatalog();
  const infra = await getInfrastructure();
  return {
    tiers: await tiersView(locale),
    disciplines: DISCIPLINES.map((d) => {
      const own = infra.disciplines[d];
      return {
        id: d,
        title: pick(catalog.disciplines[d].title, locale),
        /** Null until the discipline's first stack is published. */
        summary: own ? pick(own.summary, locale) : null,
        stacks: INFRA_STACKS[d].map((t) => stackCard(requireStack(infra.stacks[d]?.[t], `${d}/${t}`), locale)),
      };
    }),
  };
}

export async function infraDisciplineView(discipline: Discipline, locale: Locale) {
  const infra = await getInfrastructure();
  const d = requireStack(infra.disciplines[discipline], discipline);
  const published = TIERS.filter((t) => hasStack(discipline, t));
  const stacks = published.map((t) => requireStack(infra.stacks[discipline]?.[t], `${discipline}/${t}`));
  const tiers = (await tiersView(locale)).filter((t) => published.includes(t.id));
  return {
    id: discipline,
    title: pick(d.title, locale),
    summary: pick(d.summary, locale),
    tiers,
    stacks: stacks.map((s) => stackCard(s, locale)),
    controls: d.controls.map((c) => ({
      id: c.id,
      label: pick(c.label, locale),
      tiers: stacks.filter((s) => s.meta.controls.includes(c.id)).map((s) => s.meta.tier),
    })),
  };
}

export async function stackView(discipline: Discipline, tier: Tier, locale: Locale) {
  const infra = await getInfrastructure();
  const s = requireStack(infra.stacks[discipline]?.[tier], `${discipline}/${tier}`);
  const d = requireStack(infra.disciplines[discipline], discipline);
  const tiers = await tiersView(locale);
  const published = tiers.filter((t) => hasStack(discipline, t.id));
  const index = published.findIndex((t) => t.id === tier);
  const labels = new Map(d.controls.map((c) => [c.id, pick(c.label, locale)]));
  const [pipelineDiscipline, pipelineTier] = s.meta.pipeline.split("-") as [Discipline, Tier];
  const pipeline = requirePipeline(await getCatalog(), pipelineDiscipline, pipelineTier);
  return {
    discipline: { id: discipline, title: pick(d.title, locale) },
    switcher: await infraSwitcher(locale),
    tier: tiers.find((t) => t.id === tier) as TierView,
    previousTier: index > 0 ? (published[index - 1] ?? null) : null,
    nextTier: index < published.length - 1 ? (published[index + 1] ?? null) : null,
    title: pick(s.meta.title, locale),
    summary: pick(s.meta.summary, locale),
    status: s.meta.status,
    evidence: s.meta.evidence ?? null,
    stack: s.meta.stack,
    clouds: s.meta.clouds.map((c) => CLOUD_NAMES[c]),
    controls: s.meta.controls.map((c) => labels.get(c) ?? c),
    pipeline: { discipline: pipelineDiscipline, tier: pipelineTier, title: pick(pipeline.meta.title, locale) },
    inventory: s.inventory,
    graphs: s.graphs,
    readme: { html: s.readme.html[locale], headings: s.readme.headings },
    files: fileViews("infrastructure", discipline, tier, s.files),
    sourceUrl: s.sourceUrl,
  };
}

/** A stack's tutorial page: the stack, the pipeline it pairs with, the steps. */
export async function tutorialView(discipline: Discipline, tier: Tier, locale: Locale) {
  const infra = await getInfrastructure();
  const s = requireStack(infra.stacks[discipline]?.[tier], `${discipline}/${tier}`);
  const d = requireStack(infra.disciplines[discipline], discipline);
  const tiers = await tiersView(locale);
  const [pipelineDiscipline, pipelineTier] = s.meta.pipeline.split("-") as [Discipline, Tier];
  const pipeline = requirePipeline(await getCatalog(), pipelineDiscipline, pipelineTier);
  return {
    discipline: { id: discipline, title: pick(d.title, locale) },
    /** Every stack has a tutorial: the switcher moves between tutorials. */
    switcher: await infraSwitcher(locale),
    tier: tiers.find((t) => t.id === tier) as TierView,
    stack: { title: pick(s.meta.title, locale) },
    pipeline: { discipline: pipelineDiscipline, tier: pipelineTier, title: pick(pipeline.meta.title, locale) },
    tutorial: { html: s.tutorial.html[locale], headings: s.tutorial.headings },
    sourceUrl: `${s.sourceUrl.replace("/tree/", "/blob/")}/TUTORIAL.md`,
  };
}

/** Disciplines with published stacks, for the home page. */
export async function infraHomeView(locale: Locale) {
  const catalog = await getCatalog();
  const infra = await getInfrastructure();
  return INFRA_DISCIPLINES.map((d) => ({
    id: d,
    title: pick(catalog.disciplines[d].title, locale),
    summary: pick(requireStack(infra.disciplines[d], d).summary, locale),
    tiers: INFRA_STACKS[d],
  }));
}
