import { Link } from "react-router";
import { CatalogCard } from "../components/CatalogCard";
import { catalogIndexView } from "../catalog/view.server";
import { pageContext } from "../content/index.server";
import { count, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import { pagePath, pipelinePath } from "../routes.manifest";
import type { Route } from "./+types/pipelines";

export async function loader({ request }: Route.LoaderArgs) {
  const { locale, seo } = pageContext(request);
  return { locale, seo, ...(await catalogIndexView(locale)) };
}

export function meta({ loaderData }: Route.MetaArgs) {
  const ui = UI[loaderData.locale].catalog;
  return pageMeta({
    title: ui.title,
    description: ui.intro,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function Pipelines({ loaderData }: Route.ComponentProps) {
  const { locale, tiers, disciplines } = loaderData;
  const ui = UI[locale].catalog;
  return (
    <section className="page">
      <h1>{ui.title}</h1>
      <p className="lead">{ui.intro}</p>
      <p className="cross-link">
        <Link to={pagePath("infrastructure", locale)}>
          {UI[locale].infra.toInfrastructure} →
        </Link>
      </p>

      <dl className="tier-legend">
        {tiers.map((t) => (
          <div
            key={t.id}
            className={`tier-legend__item tier-legend__item--${t.id}`}
          >
            <dt>
              <span className={`badge badge--tier-${t.id}`}>{t.label}</span>{" "}
              <span className="muted">{t.team}</span>
            </dt>
            <dd>{t.summary}</dd>
          </div>
        ))}
      </dl>

      {disciplines.map((d) => (
        <section
          key={d.id}
          className="section"
          aria-labelledby={`discipline-${d.id}`}
        >
          <div className="section__header">
            <h2 id={`discipline-${d.id}`}>{d.title}</h2>
            <Link to={pipelinePath(locale, d.id)}>{ui.compareLink} →</Link>
          </div>
          <p className="prose muted">{d.summary}</p>
          <div className="grid grid--3">
            {d.pipelines.map((p) => (
              <CatalogCard
                key={p.tier}
                {...p}
                eyebrow={tiers.find((t) => t.id === p.tier)?.label ?? p.tier}
                detail={`${String(p.controls)} ${ui.controls.toLowerCase()} · ${count(p.jobs, ui.jobs)}`}
                to={pipelinePath(locale, p.discipline, p.tier)}
                stackLabel={ui.stack}
              />
            ))}
          </div>
        </section>
      ))}
    </section>
  );
}
