import { Link } from "react-router";
import { catalogIndexView, infraHomeView } from "../catalog/view.server";
import { ProjectCard } from "../components/ProjectCard";
import { Tags } from "../components/Tags";
import { pageContext } from "../content/index.server";
import { formatDate, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import { infrastructurePath, pagePath, pipelinePath } from "../routes.manifest";
import type { Route } from "./+types/home";

const FEATURED = 3;

export async function loader({ request }: Route.LoaderArgs) {
  const { locale, content, seo } = pageContext(request);
  const catalog = await catalogIndexView(locale);
  return {
    locale,
    seo,
    profile: content.profile,
    catalog: {
      tiers: catalog.tiers.map((t) => ({ id: t.id, label: t.label })),
      disciplines: catalog.disciplines.map((d) => ({
        id: d.id,
        title: d.title,
        summary: d.summary,
        /** Published tiers only: a new discipline ships one size at a time. */
        tiers: d.pipelines.map((p) => p.tier),
      })),
    },
    infrastructure: await infraHomeView(locale),
    featured: content.projects.items
      .slice(0, FEATURED)
      .map(({ body: _body, ...summary }) => summary),
  };
}

export function meta({ loaderData }: Route.MetaArgs) {
  return pageMeta({
    description: loaderData.profile.tagline,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function Home({ loaderData }: Route.ComponentProps) {
  const { locale, profile, featured, catalog, infrastructure } = loaderData;
  const ui = UI[locale];
  return (
    <>
      <section className="hero" aria-labelledby="hero-title">
        <p className="eyebrow">{profile.location}</p>
        <h1 id="hero-title">{profile.name}</h1>
        <p className="hero__title">{profile.title}</p>
        <p className="lead">{profile.tagline}</p>
        {profile.availableFrom ? (
          <p className="availability">
            <span className="availability__dot" aria-hidden="true" />
            {ui.availableFrom}
            <time dateTime={profile.availableFrom}>
              {formatDate(profile.availableFrom, locale)}
            </time>
          </p>
        ) : null}
        <p className="actions">
          <Link
            to={pagePath("pipelines", locale)}
            className="button button--primary"
          >
            {ui.home.ctaCatalog}
          </Link>
          <Link to={pagePath("projects", locale)} className="button">
            {ui.home.ctaProjects}
          </Link>
          <Link to={pagePath("contact", locale)} className="button">
            {ui.home.ctaContact}
          </Link>
        </p>
      </section>

      <section className="section prose">
        {profile.summary.map((p) => (
          <p key={p}>{p}</p>
        ))}
      </section>

      <section className="section" aria-labelledby="catalog-title">
        <div className="section__header">
          <h2 id="catalog-title">{ui.catalog.title}</h2>
          <Link to={pagePath("pipelines", locale)}>
            {ui.home.openCatalog} →
          </Link>
        </div>
        <p className="prose muted">{ui.home.catalogIntro}</p>
        <div className="grid grid--2">
          {catalog.disciplines.map((d) => (
            <article key={d.id} className="card discipline-card">
              <h3>
                <Link to={pipelinePath(locale, d.id)}>{d.title}</Link>
              </h3>
              <p>{d.summary}</p>
              <ul className="tier-links">
                {catalog.tiers
                  .filter((t) => d.tiers.includes(t.id))
                  .map((t) => (
                    <li key={t.id}>
                      <Link
                        to={pipelinePath(locale, d.id, t.id)}
                        className={`tier-link tier-link--${t.id}`}
                      >
                        <span className="visually-hidden">{d.title}, </span>
                        {t.label}
                      </Link>
                    </li>
                  ))}
              </ul>
            </article>
          ))}
        </div>
      </section>

      <section className="section" aria-labelledby="infra-title">
        <div className="section__header">
          <h2 id="infra-title">{ui.infra.title}</h2>
          <Link to={pagePath("infrastructure", locale)}>{ui.infra.open} →</Link>
        </div>
        <p className="prose muted">{ui.infra.homeIntro}</p>
        <div className="grid grid--2">
          {infrastructure.map((d) => (
            <article key={d.id} className="card discipline-card">
              <h3>
                <Link to={infrastructurePath(locale, d.id)}>{d.title}</Link>
              </h3>
              <p>{d.summary}</p>
              <ul className="tier-links">
                {catalog.tiers
                  .filter((t) => d.tiers.includes(t.id))
                  .map((t) => (
                    <li key={t.id}>
                      <Link
                        to={infrastructurePath(locale, d.id, t.id)}
                        className={`tier-link tier-link--${t.id}`}
                      >
                        <span className="visually-hidden">
                          {ui.nav.infrastructure}, {d.title},{" "}
                        </span>
                        {t.label}
                      </Link>
                    </li>
                  ))}
              </ul>
            </article>
          ))}
        </div>
      </section>

      <section className="section" aria-labelledby="highlights-title">
        <h2 id="highlights-title">{ui.home.highlights}</h2>
        <div className="grid grid--3">
          {profile.highlights.map((h) => (
            <article key={h.label} className="card">
              <h3>{h.label}</h3>
              <p>{h.text}</p>
            </article>
          ))}
        </div>
      </section>

      <section className="section" aria-labelledby="stack-title">
        <h2 id="stack-title">{ui.home.coreStack}</h2>
        <Tags items={profile.coreStack} />
      </section>

      <section className="section" aria-labelledby="featured-title">
        <div className="section__header">
          <h2 id="featured-title">{ui.home.featured}</h2>
          <Link to={pagePath("projects", locale)}>{ui.home.allProjects} →</Link>
        </div>
        <div className="grid grid--3">
          {featured.map((p) => (
            <ProjectCard key={p.slug} project={p} locale={locale} />
          ))}
        </div>
      </section>
    </>
  );
}
