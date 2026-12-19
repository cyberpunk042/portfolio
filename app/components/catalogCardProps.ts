/**
 * Card props for a pipeline or a stack, shared by the catalogue index pages
 * and the discipline pages, so every card says the same things the same way.
 */
import type {
  PipelineCardView,
  StackCardView,
  TierView,
} from "../catalog/view.server";
import type { Locale } from "../content/types";
import { count, UI } from "../i18n/ui";
import { infrastructurePath, pipelinePath } from "../routes.manifest";
import type { CatalogCardProps } from "./CatalogCard";

/**
 * Versioned Terraform items ("Terraform 1.17", "aws provider 6.75"): the
 * kind line already says Terraform. Both alternatives are anchored.
 */
const TERRAFORM_ITEM = /^(?:Terraform|[\w-]+ provider) \d/;

/**
 * The tier's name and its size on one line ("150+ engineers"); the tier
 * legend above the grid says the rest ("…, compliance obligations").
 */
function who(tiers: readonly TierView[], tier: string, locale: Locale) {
  const t = tiers.find((candidate) => candidate.id === tier);
  const engineers = UI[locale].catalog.engineers.toLowerCase();
  return {
    tierLabel: t?.label ?? tier,
    team: t ? `${t.headcount} ${engineers}` : "",
  };
}

export function pipelineCardProps(
  p: PipelineCardView,
  tiers: readonly TierView[],
  locale: Locale,
): CatalogCardProps {
  const ui = UI[locale].catalog;
  return {
    tier: p.tier,
    ...who(tiers, p.tier, locale),
    kind: [
      ui.cardKind,
      count(p.jobs, ui.jobs),
      count(p.controls, ui.controlCount),
    ],
    title: p.title,
    why: p.why,
    summary: p.summary,
    stack: p.stack,
    to: pipelinePath(locale, p.discipline, p.tier),
    cta: ui.open,
    labels: { why: ui.cardWhy, how: ui.cardHow, stack: ui.stack },
  };
}

export function stackCardProps(
  s: StackCardView,
  tiers: readonly TierView[],
  locale: Locale,
): CatalogCardProps {
  const ui = UI[locale].catalog;
  const infra = UI[locale].infra;
  const providers = new Intl.ListFormat(locale, {
    style: "long",
    type: "conjunction",
  }).format(s.clouds);
  return {
    tier: s.tier,
    ...who(tiers, s.tier, locale),
    kind: [
      `${infra.cardKind} ${providers}`,
      count(s.roots, infra.roots),
      count(s.resources, infra.resources),
    ],
    title: s.title,
    why: s.why,
    summary: s.summary,
    // The kind line names Terraform; the chips keep room for what it builds.
    stack: s.stack.filter((item) => !TERRAFORM_ITEM.test(item)),
    to: infrastructurePath(locale, s.discipline, s.tier),
    cta: infra.openStack,
    labels: { why: ui.cardWhy, how: ui.cardHow, stack: ui.stack },
  };
}
