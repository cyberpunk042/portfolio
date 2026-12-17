import { CatalogSwitcher } from "../components/CatalogSwitcher";
import { PageToc } from "../components/PageToc";
import { PipelinePager } from "../components/PipelinePager";
import { PipelineGraph } from "../components/PipelineGraph";
import { Tags } from "../components/Tags";
import { fileAnchor, groupFiles } from "../catalog/files";
import { isDiscipline, isTier } from "../catalog/ids";
import { pipelineView } from "../catalog/view.server";
import { pageContext } from "../content/index.server";
import { count, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import { breadcrumbTrail } from "../lib/breadcrumbs";
import { pagePath, pipelinePath } from "../routes.manifest";
import highlightStyles from "@wooorm/starry-night/style/both?url";
import type { Route } from "./+types/pipeline";

export const links: Route.LinksFunction = () => [
  { rel: "stylesheet", href: highlightStyles },
];

export async function loader({ request, params }: Route.LoaderArgs) {
  const { locale, seo } = pageContext(request);
  if (!isDiscipline(params.discipline) || !isTier(params.tier)) {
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
    stack,
    controls,
    graphs,
    readme,
    files,
    sourceUrl,
  } = loaderData;
  const ui = UI[locale].catalog;
  const fileGroups = groupFiles(files);
  const groupAnchor = (folder: string | null) =>
    `files-${fileAnchor(folder ?? "root").slice("file-".length)}`;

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
            locale={locale}
            caption={ui.title}
            unit={ui.engineers}
            disciplines={switcher.disciplines}
            tiers={switcher.tiers}
            current={{ discipline: discipline.id, tier: tier.id }}
          />
          <PageToc
            label={ui.onThisPage}
            items={[
              { id: "overview", label: ui.overview },
              { id: "graph", label: ui.graph },
              {
                id: "readme",
                label: ui.readme,
                children: readme.headings.map((h) => ({
                  id: h.id,
                  label: h.text,
                })),
              },
              {
                id: "files",
                label: `${ui.files} (${files.length})`,
                children: fileGroups.map((group) => ({
                  id: groupAnchor(group.folder),
                  label: group.folder ? `${group.folder}/` : ui.rootFiles,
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
                <dt>{ui.tier}</dt>
                <dd>
                  {tier.label} — {tier.summary}
                </dd>
              </div>
              <div>
                <dt>{UI[locale].projects.status}</dt>
                <dd>{ui.status[status]}</dd>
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

          <section id="graph" className="section" aria-labelledby="graph-title">
            <h2 id="graph-title">{ui.graph}</h2>
            <p className="muted prose">{ui.graphIntro}</p>
            {graphs.map((g) => (
              <PipelineGraph key={g.path} graph={g} ui={ui} />
            ))}
          </section>

          <section
            id="readme"
            className="section"
            aria-labelledby="readme-title"
          >
            <h2 id="readme-title">{ui.readme}</h2>
            {ui.readmeLanguageNote ? (
              <p className="callout callout--info" lang={locale}>
                {ui.readmeLanguageNote}
              </p>
            ) : null}
            {/* Produced at build time from the repository README by
            app/catalog/markdown.server.ts with raw HTML disabled. */}
            <div
              className="markdown prose"
              lang="en"
              dangerouslySetInnerHTML={{ __html: readme.html }}
            />
          </section>

          <section id="files" className="section" aria-labelledby="files-title">
            <h2 id="files-title">{ui.files}</h2>
            <p className="muted">{ui.filesIntro}</p>
            {fileGroups.map((group) => (
              <div key={group.folder ?? ""} className="file-group">
                <h3
                  id={groupAnchor(group.folder)}
                  className="file-group__title"
                >
                  <code>
                    {group.folder ? `${group.folder}/` : ui.rootFiles}
                  </code>
                  <span className="muted">
                    {count(group.files.length, ui.fileCount)}
                  </span>
                </h3>
                {group.files.map((f) => (
                  <details
                    key={f.path}
                    id={fileAnchor(f.path)}
                    className="file"
                  >
                    <summary>
                      <code>{f.path}</code>
                      <span className="muted">
                        {f.language ?? "text"} · {count(f.lines, ui.lines)}
                      </span>
                    </summary>
                    <pre className="code" lang="en" tabIndex={0}>
                      <code dangerouslySetInnerHTML={{ __html: f.html }} />
                    </pre>
                  </details>
                ))}
              </div>
            ))}
          </section>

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
