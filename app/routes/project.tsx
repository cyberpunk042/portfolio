import { Link } from "react-router";
import { Blocks } from "../components/Blocks";
import { Tags } from "../components/Tags";
import { pageContext } from "../content/index.server";
import { UI } from "../i18n/ui";
import { breadcrumbTrail } from "../lib/breadcrumbs";
import { pageMeta } from "../lib/seo";
import { pagePath, pipelinePath } from "../routes.manifest";
import type { Route } from "./+types/project";

export function loader({ request, params }: Route.LoaderArgs) {
  const { locale, content, seo } = pageContext(request);
  const project = content.projects.items.find((p) => p.slug === params.slug);
  if (!project) {
    // React Router contract: a thrown Response becomes an ErrorResponse (404).
    // eslint-disable-next-line @typescript-eslint/only-throw-error
    throw new Response(null, { status: 404, statusText: "Not Found" });
  }
  return {
    locale,
    seo,
    project,
    breadcrumbs: breadcrumbTrail(
      locale,
      [{ label: UI[locale].nav.projects, to: pagePath("projects", locale) }],
      project.title,
    ),
  };
}

export function meta({ loaderData }: Route.MetaArgs) {
  // Typed as always present, but undefined at runtime when the loader threw
  // (unknown slug reached by client-side navigation) and the boundary renders.
  // eslint-disable-next-line @typescript-eslint/no-unnecessary-condition
  if (!loaderData) return [];
  return pageMeta({
    title: loaderData.project.title,
    description: loaderData.project.summary,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function ProjectPage({ loaderData }: Route.ComponentProps) {
  const { locale, project } = loaderData;
  const ui = UI[locale];
  return (
    <article className="page">
      <header className="page__header">
        <p className="eyebrow">
          <span className={`badge badge--${project.kind}`}>
            {project.kind === "open-source"
              ? ui.projects.openSource
              : ui.projects.professional}
          </span>
          <span>
            {project.context} · {project.period}
          </span>
        </p>
        <h1>{project.title}</h1>
        <p className="lead">{project.summary}</p>
        <Tags items={project.tags} label={ui.projects.stack} />
      </header>

      {project.status || project.links.length > 0 ? (
        <dl className="facts">
          {project.status ? (
            <div>
              <dt>{ui.projects.status}</dt>
              <dd>{project.status}</dd>
            </div>
          ) : null}
          {project.links.length > 0 ? (
            <div>
              <dt>{ui.projects.links}</dt>
              <dd>
                <ul className="inline-list">
                  {project.pipeline ? (
                    <li>
                      <Link
                        to={pipelinePath(
                          locale,
                          project.pipeline.discipline,
                          project.pipeline.tier,
                        )}
                      >
                        {ui.projects.inCatalogue}
                      </Link>
                    </li>
                  ) : null}
                  {project.links.map((l) => (
                    <li key={l.href}>
                      <a href={l.href} rel="noreferrer">
                        {l.label} ↗
                      </a>
                    </li>
                  ))}
                </ul>
              </dd>
            </div>
          ) : null}
        </dl>
      ) : null}

      <Blocks blocks={project.body} locale={locale} />
    </article>
  );
}
