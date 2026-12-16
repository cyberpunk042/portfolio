import { Link } from "react-router";
import { ProjectCard } from "../components/ProjectCard";
import { Tags } from "../components/Tags";
import { pageContext } from "../content/index.server";
import { formatDate, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import { pagePath } from "../routes.manifest";
import type { Route } from "./+types/home";

const FEATURED = 3;

export function loader({ request }: Route.LoaderArgs) {
  const { locale, content, seo } = pageContext(request);
  return {
    locale,
    seo,
    profile: content.profile,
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
  const { locale, profile, featured } = loaderData;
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
            to={pagePath("projects", locale)}
            className="button button--primary"
          >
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
