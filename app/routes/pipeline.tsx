import { Link } from "react-router";
import { CatalogSwitcher } from "../components/CatalogSwitcher";
import { PageToc } from "../components/PageToc";
import { PipelinePager } from "../components/PipelinePager";
import { PipelineGraph } from "../components/PipelineGraph";
import { Tags } from "../components/Tags";
import {
  exampleTocItems,
  FilesSection,
  ReadmeSection,
} from "../components/ExampleSections";
import { hasPipeline, isDiscipline, isTier } from "../catalog/ids";
import { pipelineView } from "../catalog/view.server";
import { pageContext } from "../content/index.server";
import { UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import { breadcrumbTrail } from "../lib/breadcrumbs";
import {
  infrastructurePath,
  pagePath,
  pipelinePath,
  tutorialPath,
} from "../routes.manifest";
import highlightStyles from "@wooorm/starry-night/style/both?url";
import type { Route } from "./+types/pipeline";

export const links: Route.LinksFunction = () => [
  { rel: "stylesheet", href: highlightStyles },
];

export async function loader({ request, params }: Route.LoaderArgs) {
  const { locale, seo } = pageContext(request);
  if (
    !isDiscipline(params.discipline) ||
    !isTier(params.tier) ||
    !hasPipeline(params.discipline, params.tier)
  ) {
    // React Router contract: a thrown Response becomes an ErrorResponse (404).
    // eslint-disable-next-line @typescript-eslint/only-throw-error
    throw new Response(null, { status: 404, statusText: "Not Found" });
  }
  const view = await pipelineView(params.discipline, params.tier, locale);
  return {
    locale,
    seo,
    ...view,
    breadcrumbs: breadcrumbTrail(
      locale,
      [
        { label: UI[locale].nav.pipelines, to: pagePath("pipelines", locale) },
        {
          label: view.discipline.title,
          to: pipelinePath(locale, view.discipline.id),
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
    title: `${loaderData.title} · ${loaderData.discipline.title} · ${loaderData.tier.label}`,
    description: loaderData.summary,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function PipelinePage({ loaderData }: Route.ComponentProps) {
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
    controls,
    graphs,
    readme,
    files,
    sourceUrl,
    hasInfrastructure,
  } = loaderData;
  const ui = UI[locale].catalog;

  return (
    <article className="page pipeline-page">
      <header className="page__header">
        <p className="eyebrow">
          <span className={`badge badge--tier-${tier.id}`}>{tier.label}</span>
          <span>
            {discipline.title} · {tier.team}
          </span>
        </p>
        <h1>{title}</h1>
        <p className="lead">{summary}</p>
      </header>

      <div className="pipeline-layout">
        <div className="pipeline-rail">
          <CatalogSwitcher
            caption={ui.title}
            unit={ui.engineers}
            disciplines={switcher.disciplines}
            tiers={switcher.tiers}
            available={switcher.available}
            unavailableLabel={ui.notPublished}
            current={{ discipline: discipline.id, tier: tier.id }}
            pathFor={(d, t) => pipelinePath(locale, d, t)}
          />
          <PageToc
            label={ui.onThisPage}
            currentLabel={ui.currentSection}
            items={[
              { id: "overview", label: ui.overview },
              { id: "graph", label: ui.graph },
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
              {hasInfrastructure ? (
                <div>
                  <dt>{UI[locale].infra.tutorial.title}</dt>
                  <dd>
                    <Link to={tutorialPath(locale, discipline.id, tier.id)}>
                      {UI[locale].infra.tutorial.link} →
                    </Link>
                  </dd>
                </div>
              ) : null}
              <div>
                <dt>{UI[locale].projects.status}</dt>
                <dd>
                  {ui.status[status]}
                  {evidence ? (
                    <>
                      {" · "}
                      <a href={evidence} rel="noreferrer">
                        {ui.evidence} ↗
                      </a>
                    </>
                  ) : null}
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
                  {hasInfrastructure ? (
                    <>
                      {" · "}
                      <Link
                        to={infrastructurePath(locale, discipline.id, tier.id)}
                      >
                        {UI[locale].infra.deploysTo} →
                      </Link>
                    </>
                  ) : null}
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

          <section id="graph" className="section" aria-labelledby="graph-title">
            <h2 id="graph-title">{ui.graph}</h2>
            <p className="muted prose">{ui.graphIntro}</p>
            {graphs.map((g) => (
              <PipelineGraph key={g.path} graph={g} ui={ui} />
            ))}
          </section>

          <ReadmeSection ui={ui} locale={locale} html={readme.html} />
          <FilesSection ui={ui} intro={ui.filesIntro} files={files} />

          <PipelinePager
            label={ui.pagerLabel}
            previousLabel={ui.previous}
            nextLabel={ui.next}
            previous={
              previousTier
                ? {
                    to: pipelinePath(locale, discipline.id, previousTier.id),
                    label: previousTier.label,
                    detail: previousTier.team,
                  }
                : null
            }
            next={
              nextTier
                ? {
                    to: pipelinePath(locale, discipline.id, nextTier.id),
                    label: nextTier.label,
                    detail: nextTier.team,
                  }
                : null
            }
            compare={{
              to: pipelinePath(locale, discipline.id),
              label: ui.compareLink,
            }}
            backToTop={ui.backToTop}
          />
        </div>
      </div>
    </article>
  );
}
