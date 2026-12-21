import { Link } from "react-router";
import { CatalogSwitcher } from "../components/CatalogSwitcher";
import {
  exampleTocItems,
  FilesSection,
  ReadmeSection,
} from "../components/ExampleSections";
import { PageToc } from "../components/PageToc";
import { PipelineGraph } from "../components/PipelineGraph";
import { PipelinePager } from "../components/PipelinePager";
import { ResourceInventory, rootAnchor } from "../components/ResourceInventory";
import { Tags } from "../components/Tags";
import { hasStack, isDiscipline, isTier } from "../catalog/ids";
import { stackView } from "../catalog/view.server";
import { pageContext } from "../content/index.server";
import { count, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import { breadcrumbTrail } from "../lib/breadcrumbs";
import {
  infrastructurePath,
  pagePath,
  pipelinePath,
  tutorialPath,
} from "../routes.manifest";
import highlightStyles from "@wooorm/starry-night/style/both?url";
import type { Route } from "./+types/stack";

export const links: Route.LinksFunction = () => [
  { rel: "stylesheet", href: highlightStyles },
];

export async function loader({ request, params }: Route.LoaderArgs) {
  const { locale, seo } = pageContext(request);
  if (
    !isDiscipline(params.discipline) ||
    !isTier(params.tier) ||
    !hasStack(params.discipline, params.tier)
  ) {
    // React Router contract: a thrown Response becomes an ErrorResponse (404).
    // eslint-disable-next-line @typescript-eslint/only-throw-error
    throw new Response(null, { status: 404, statusText: "Not Found" });
  }
  const view = await stackView(params.discipline, params.tier, locale);
  return {
    locale,
    seo,
    ...view,
    breadcrumbs: breadcrumbTrail(
      locale,
      [
        {
          label: UI[locale].nav.infrastructure,
          to: pagePath("infrastructure", locale),
        },
        {
          label: view.discipline.title,
          to: infrastructurePath(locale, view.discipline.id),
        },
      ],
      view.tier.label,
    ),
  };
}

export function meta({ loaderData }: Route.MetaArgs) {
  // Undefined at runtime when the loader threw (see project.tsx).
  // eslint-disable-next-line @typescript-eslint/no-unnecessary-condition
  if (!loaderData) return [];
  return pageMeta({
    title: `${loaderData.title} · ${UI[loaderData.locale].nav.infrastructure} · ${loaderData.discipline.title} · ${loaderData.tier.label}`,
    description: loaderData.summary,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function StackPage({ loaderData }: Route.ComponentProps) {
  const {
    locale,
    discipline,
    switcher,
    tier,
    previousTier,
    nextTier,
    title,
    summary,
    status,
    evidence,
    stack,
    clouds,
    controls,
    pipeline,
    inventory,
    graphs,
    readme,
    files,
    sourceUrl,
  } = loaderData;
  const ui = UI[locale].catalog;
  const infra = UI[locale].infra;
  const total = inventory.reduce((n, r) => n + r.total, 0);

  return (
    <article className="page pipeline-page">
      <header className="page__header">
        <p className="eyebrow">
          <span className={`badge badge--tier-${tier.id}`}>{tier.label}</span>
          <span>
            {UI[locale].nav.infrastructure} · {discipline.title} · {tier.team}
          </span>
        </p>
        <h1>{title}</h1>
        <p className="lead">{summary}</p>
      </header>

      <div className="pipeline-layout">
        <div className="pipeline-rail">
          <CatalogSwitcher
            caption={infra.title}
            unit={ui.engineers}
            disciplines={switcher.disciplines}
            tiers={switcher.tiers}
            current={{ discipline: discipline.id, tier: tier.id }}
            pathFor={(d, t) => infrastructurePath(locale, d, t)}
            available={switcher.available}
            unavailableLabel={infra.notPublished}
          />
          <PageToc
            label={ui.onThisPage}
            currentLabel={ui.currentSection}
            items={[
              { id: "overview", label: ui.overview },
              {
                id: "inventory",
                label: infra.inventory,
                children: inventory.map((r) => ({
                  id: rootAnchor(r.path),
                  label: `${r.path}/`,
                })),
              },
              { id: "graph", label: infra.graph },
              ...exampleTocItems(ui, readme, files),
            ]}
          />
        </div>

        <div className="pipeline-layout__main">
          <section
            id="overview"
            className="section"
            aria-labelledby="overview-title"
          >
            <h2 id="overview-title">{ui.overview}</h2>
            <dl className="facts">
              <div>
                <dt>{ui.tier}</dt>
                <dd>
                  {tier.label} — {tier.summary}
                </dd>
              </div>
              <div>
                <dt>{infra.pipeline}</dt>
                <dd>
                  <Link
                    to={pipelinePath(
                      locale,
                      pipeline.discipline,
                      pipeline.tier,
                    )}
                  >
                    {pipeline.title}
                  </Link>
                </dd>
              </div>
              <div>
                <dt>{infra.tutorial.title}</dt>
                <dd>
                  <Link to={tutorialPath(locale, discipline.id, tier.id)}>
                    {infra.tutorial.link} →
                  </Link>
                </dd>
              </div>
              <div>
                <dt>{UI[locale].projects.status}</dt>
                <dd>
                  {infra.status[status]}
                  {evidence ? (
                    <>
                      {" · "}
                      <a href={evidence} rel="noreferrer">
                        {infra.evidence} ↗
                      </a>
                    </>
                  ) : null}
                </dd>
              </div>
              <div>
                <dt>{infra.clouds}</dt>
                <dd>
                  <Tags items={clouds} />
                </dd>
              </div>
              <div>
                <dt>{ui.stack}</dt>
                <dd>
                  <Tags items={stack} />
                </dd>
              </div>
              <div>
                <dt>{UI[locale].projects.links}</dt>
                <dd>
                  <a href={sourceUrl} rel="noreferrer">
                    {ui.source} ↗
                  </a>
                </dd>
              </div>
            </dl>
            <h3>{ui.controls}</h3>
            <ul className="checklist">
              {controls.map((c) => (
                <li key={c}>{c}</li>
              ))}
            </ul>
          </section>

          <section
            id="inventory"
            className="section"
            aria-labelledby="inventory-title"
          >
            <h2 id="inventory-title">{infra.inventory}</h2>
            <p className="muted prose">{infra.inventoryIntro}</p>
            <p>
              <strong>
                {count(inventory.length, infra.roots)} ·{" "}
                {count(total, infra.resources)}
              </strong>
            </p>
            <ResourceInventory roots={inventory} labels={infra} />
          </section>

          <section id="graph" className="section" aria-labelledby="graph-title">
            <h2 id="graph-title">{infra.graph}</h2>
            <p className="muted prose">{infra.graphIntro}</p>
            {graphs.map((g) => (
              <PipelineGraph key={g.path} graph={g} ui={ui} />
            ))}
          </section>

          <ReadmeSection ui={ui} locale={locale} html={readme.html} />
          <FilesSection ui={ui} intro={infra.filesIntro} files={files} />

          <PipelinePager
            label={infra.pagerLabel}
            previousLabel={ui.previous}
            nextLabel={ui.next}
            previous={
              previousTier
                ? {
                    to: infrastructurePath(
                      locale,
                      discipline.id,
                      previousTier.id,
                    ),
                    label: previousTier.label,
                    detail: previousTier.team,
                  }
                : null
            }
            next={
              nextTier
                ? {
                    to: infrastructurePath(locale, discipline.id, nextTier.id),
                    label: nextTier.label,
                    detail: nextTier.team,
                  }
                : null
            }
            compare={{
              to: infrastructurePath(locale, discipline.id),
              label: infra.compareLink,
            }}
            backToTop={ui.backToTop}
          />
        </div>
      </div>
    </article>
  );
}
