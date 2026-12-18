import { Link } from "react-router";
import { CatalogCard } from "../components/CatalogCard";
import { INFRA_DISCIPLINES, isDiscipline } from "../catalog/ids";
import { infraDisciplineView } from "../catalog/view.server";
import { pageContext } from "../content/index.server";
import { count, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import { breadcrumbTrail } from "../lib/breadcrumbs";
import { infrastructurePath, pagePath, pipelinePath } from "../routes.manifest";
import type { Route } from "./+types/infrastructure-discipline";

export async function loader({ request, params }: Route.LoaderArgs) {
  const { locale, seo } = pageContext(request);
  if (
    !isDiscipline(params.discipline) ||
    !INFRA_DISCIPLINES.includes(params.discipline)
  ) {
    // React Router contract: a thrown Response becomes an ErrorResponse (404).
    // eslint-disable-next-line @typescript-eslint/only-throw-error
    throw new Response(null, { status: 404, statusText: "Not Found" });
  }
  const view = await infraDisciplineView(params.discipline, locale);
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
      ],
      view.title,
    ),
  };
}

export function meta({ loaderData }: Route.MetaArgs) {
  // Undefined at runtime when the loader threw (see project.tsx).
  // eslint-disable-next-line @typescript-eslint/no-unnecessary-condition
  if (!loaderData) return [];
  return pageMeta({
    title: `${loaderData.title} · ${UI[loaderData.locale].infra.title}`,
    description: loaderData.summary,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function InfrastructureDiscipline({
  loaderData,
}: Route.ComponentProps) {
  const { locale, id, title, summary, tiers, stacks, controls } = loaderData;
  const ui = UI[locale].catalog;
  const infra = UI[locale].infra;
  return (
    <section className="page">
      <h1>{title}</h1>
      <p className="lead">{summary}</p>
      <p className="cross-link">
        <Link to={pipelinePath(locale, id)}>{infra.toPipelines} →</Link>
      </p>

      <section className="section">
        <h2 id="compare-title">{ui.compare}</h2>
        <p className="muted prose">{infra.compareIntro}</p>
        <div
          className="table-wrap"
          role="region"
          aria-labelledby="compare-title"
          tabIndex={0}
        >
          <table className="control-matrix">
            <thead>
              <tr>
                <th scope="col">{ui.control}</th>
                {tiers.map((t) => (
                  <th key={t.id} scope="col" className="control-matrix__tier">
                    <Link to={infrastructurePath(locale, id, t.id)}>
                      {t.label}
                    </Link>
                    <span className="muted">{t.team}</span>
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {controls.map((c) => (
                <tr key={c.id}>
                  <th scope="row">{c.label}</th>
                  {tiers.map((t) => {
                    const on = c.tiers.includes(t.id);
                    return (
                      <td
                        key={t.id}
                        className={
                          on ? "control-matrix__on" : "control-matrix__off"
                        }
                      >
                        <span aria-hidden="true">{on ? "●" : "–"}</span>
                        <span className="visually-hidden">
                          {on ? ui.included : ui.notIncluded}
                        </span>
                      </td>
                    );
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      <section className="section" aria-labelledby="stacks-title">
        <h2 id="stacks-title">{infra.stacks}</h2>
        <div className="grid grid--3">
          {stacks.map((p) => (
            <CatalogCard
              key={p.tier}
              {...p}
              eyebrow={tiers.find((t) => t.id === p.tier)?.label ?? p.tier}
              detail={`${count(p.roots, infra.roots)} · ${count(p.resources, infra.resources)}`}
              to={infrastructurePath(locale, p.discipline, p.tier)}
              stackLabel={ui.stack}
            />
          ))}
        </div>
      </section>
    </section>
  );
}
