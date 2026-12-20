import { Link } from "react-router";
import { CatalogSwitcher } from "../components/CatalogSwitcher";
import { ReadmeSection } from "../components/ExampleSections";
import { PageToc } from "../components/PageToc";
import { hasStack, isDiscipline, isTier } from "../catalog/ids";
import { tutorialView } from "../catalog/view.server";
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
import type { Route } from "./+types/tutorial";

/**
 * A stack's TUTORIAL.md: setting up the stack and the pipeline it pairs with,
 * in order, with every value and the command that produces it. The stack's
 * page explains what each part is and why; this page is the procedure.
 */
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
  const view = await tutorialView(params.discipline, params.tier, locale);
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
        {
          label: view.tier.label,
          to: infrastructurePath(locale, view.discipline.id, view.tier.id),
        },
      ],
      UI[locale].infra.tutorial.title,
    ),
  };
}

export function meta({ loaderData }: Route.MetaArgs) {
  // Undefined at runtime when the loader threw (see project.tsx).
  // eslint-disable-next-line @typescript-eslint/no-unnecessary-condition
  if (!loaderData) return [];
  const t = UI[loaderData.locale].infra.tutorial;
  return pageMeta({
    title: `${t.title} · ${loaderData.stack.title} · ${loaderData.discipline.title} · ${loaderData.tier.label}`,
    description: t.lead,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function TutorialPage({ loaderData }: Route.ComponentProps) {
  const {
    locale,
    discipline,
    switcher,
    tier,
    stack,
    pipeline,
    tutorial,
    sourceUrl,
  } = loaderData;
  const ui = UI[locale].catalog;
  const infra = UI[locale].infra;
  const t = infra.tutorial;

  return (
    <article className="page pipeline-page">
      <header className="page__header">
        <p className="eyebrow">
          <span className={`badge badge--tier-${tier.id}`}>{tier.label}</span>
          <span>
            {t.title} · {discipline.title} · {tier.team}
          </span>
        </p>
        <h1>
          {t.title} · {stack.title}
        </h1>
        <p className="lead">{t.lead}</p>
      </header>

      <div className="pipeline-layout">
        <div className="pipeline-rail">
          <CatalogSwitcher
            caption={t.title}
            unit={ui.engineers}
            disciplines={switcher.disciplines}
            tiers={switcher.tiers}
            current={{ discipline: discipline.id, tier: tier.id }}
            pathFor={(d, tr) => tutorialPath(locale, d, tr)}
            available={switcher.available}
            unavailableLabel={infra.notPublished}
          />
          <PageToc
            label={ui.onThisPage}
            currentLabel={ui.currentSection}
            items={[
              { id: "overview", label: ui.overview },
              {
                id: "tutorial",
                label: t.steps,
                children: tutorial.headings.map((h) => ({
                  id: h.id,
                  label: h.text,
                })),
              },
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
                <dt>{UI[locale].nav.infrastructure}</dt>
                <dd>
                  <Link to={infrastructurePath(locale, discipline.id, tier.id)}>
                    {stack.title}
                  </Link>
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
                <dt>{UI[locale].projects.links}</dt>
                <dd>
                  <a href={sourceUrl} rel="noreferrer">
                    {ui.source} ↗
                  </a>
                </dd>
              </div>
            </dl>
          </section>

          <ReadmeSection
            ui={ui}
            locale={locale}
            html={tutorial.html}
            id="tutorial"
            title={t.steps}
            languageNote={t.languageNote}
          />
        </div>
      </div>
    </article>
  );
}
