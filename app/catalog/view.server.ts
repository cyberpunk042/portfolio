/**
 * Locale-resolved, serialisable views of the catalogue for route loaders.
 * Loaders return only what each page renders.
 */
import type { Locale } from "../content/types";
import { getCatalog, type Pipeline } from "./catalog.server";
import { DISCIPLINES, TIERS, type Discipline, type Localized, type Tier } from "./schema";

const pick = (value: Localized, locale: Locale) => value[locale];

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
      pipelines: TIERS.map((t) => card(catalog.pipelines[d][t], locale)),
    })),
  };
}

export async function disciplineView(discipline: Discipline, locale: Locale) {
  const catalog = await getCatalog();
  const d = catalog.disciplines[discipline];
  const pipelines = TIERS.map((t) => catalog.pipelines[discipline][t]);
  return {
    id: discipline,
    title: pick(d.title, locale),
    summary: pick(d.summary, locale),
    tiers: await tiersView(locale),
    pipelines: pipelines.map((p) => card(p, locale)),
    controls: d.controls.map((c) => ({
      id: c.id,
      label: pick(c.label, locale),
      tiers: TIERS.filter((t) => catalog.pipelines[discipline][t].meta.controls.includes(c.id)),
    })),
  };
}

export async function pipelineView(discipline: Discipline, tier: Tier, locale: Locale) {
  const catalog = await getCatalog();
  const p = catalog.pipelines[discipline][tier];
  const d = catalog.disciplines[discipline];
  const tiers = await tiersView(locale);
  const index = TIERS.indexOf(tier);
  const labels = new Map(d.controls.map((c) => [c.id, pick(c.label, locale)]));
  return {
    discipline: { id: discipline, title: pick(d.title, locale) },
    /** Every discipline and tier, for the catalogue switcher (UX-2). */
    switcher: {
      disciplines: DISCIPLINES.map((id) => ({ id, title: pick(catalog.disciplines[id].title, locale) })),
      tiers: tiers.map((t) => ({ id: t.id, label: t.label, headcount: t.headcount })),
    },
    tier: tiers[index] as TierView,
    previousTier: index > 0 ? (tiers[index - 1] ?? null) : null,
    nextTier: index < TIERS.length - 1 ? (tiers[index + 1] ?? null) : null,
    title: pick(p.meta.title, locale),
    summary: pick(p.meta.summary, locale),
    status: p.meta.status,
    stack: p.meta.stack,
    controls: p.meta.controls.map((c) => labels.get(c) ?? c),
    graphs: p.graphs,
    readme: p.readme,
    files: p.files,
    sourceUrl: p.sourceUrl,
  };
}
