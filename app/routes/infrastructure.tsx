import { Link } from "react-router";
import { CatalogCard } from "../components/CatalogCard";
import { infraIndexView } from "../catalog/view.server";
import { pageContext } from "../content/index.server";
import { count, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import { infrastructurePath, pagePath, pipelinePath } from "../routes.manifest";
import type { Route } from "./+types/infrastructure";

export async function loader({ request }: Route.LoaderArgs) {
  const { locale, seo } = pageContext(request);
  return { locale, seo, ...(await infraIndexView(locale)) };
}

export function meta({ loaderData }: Route.MetaArgs) {
  const ui = UI[loaderData.locale].infra;
  return pageMeta({
    title: ui.title,
    description: ui.intro,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function Infrastructure({ loaderData }: Route.ComponentProps) {
  const { locale, tiers, disciplines } = loaderData;
  const ui = UI[locale].catalog;
  const infra = UI[locale].infra;
  return (
    <section className="page">
      <h1>{infra.title}</h1>
      <p className="lead">{infra.intro}</p>
      <p className="cross-link">
        <Link to={pagePath("pipelines", locale)}>{infra.toPipelines} →</Link>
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
            {d.stacks.length > 0 ? (
              <Link to={infrastructurePath(locale, d.id)}>
                {infra.compareLink} →
              </Link>
            ) : (
              <Link to={pipelinePath(locale, d.id)}>
                {UI[locale].nav.pipelines} →
              </Link>
            )}
          </div>
          {d.summary ? (
            <p className="prose muted">{d.summary}</p>
          ) : (
            <p className="callout callout--info">{infra.planned}</p>
          )}
          {d.stacks.length > 0 ? (
            <div className="grid grid--3">
              {d.stacks.map((s) => (
                <CatalogCard
                  key={s.tier}
                  {...s}
                  eyebrow={tiers.find((t) => t.id === s.tier)?.label ?? s.tier}
                  detail={`${count(s.roots, infra.roots)} · ${count(s.resources, infra.resources)}`}
                  to={infrastructurePath(locale, s.discipline, s.tier)}
                  stackLabel={ui.stack}
                />
              ))}
            </div>
          ) : null}
        </section>
      ))}
    </section>
  );
}
