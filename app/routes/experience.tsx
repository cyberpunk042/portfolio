import { Tags } from "../components/Tags";
import { pageContext } from "../content/index.server";
import { formatPeriod, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import type { Route } from "./+types/experience";

export function loader({ request }: Route.LoaderArgs) {
  const { locale, content, seo } = pageContext(request);
  return { locale, seo, experience: content.experience };
}

export function meta({ loaderData }: Route.MetaArgs) {
  return pageMeta({
    title: UI[loaderData.locale].nav.experience,
    description: loaderData.experience.intro,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function Experience({ loaderData }: Route.ComponentProps) {
  const { locale, experience } = loaderData;
  const ui = UI[locale];
  return (
    <section className="page">
      <h1>{ui.nav.experience}</h1>
      <p className="lead">{experience.intro}</p>

      <ol className="timeline">
        {experience.roles.map((role) => (
          <li key={role.id} className="timeline__item">
            <article className="role" aria-labelledby={`role-${role.id}`}>
              <header className="role__header">
                <h2 id={`role-${role.id}`}>
                  {role.title}{" "}
                  <span className="role__company">— {role.company}</span>
                </h2>
                <p className="role__meta">
                  <time dateTime={role.start}>
                    {formatPeriod(role.start, role.end, locale)}
                  </time>{" "}
                  · {role.location}
                  {role.team ? <> · {role.team}</> : null}
                </p>
              </header>
              <ul className="role__bullets">
                {role.bullets.map((b) => (
                  <li key={b}>{b}</li>
                ))}
              </ul>
              {role.projects && role.projects.length > 0 ? (
                <>
                  <h3>{ui.experience.projects}</h3>
                  <dl className="definitions definitions--compact">
                    {role.projects.map((p) => (
                      <div key={p.label} className="definitions__item">
                        <dt>{p.label}</dt>
                        <dd>{p.text}</dd>
                      </div>
                    ))}
                  </dl>
                </>
              ) : null}
              <Tags items={role.tech} label={ui.experience.stack} />
            </article>
          </li>
        ))}
      </ol>

      <div className="grid grid--2 section">
        <section aria-labelledby="earlier-title">
          <h2 id="earlier-title">{ui.experience.earlier}</h2>
          <ul className="plain-list">
            {experience.earlier.map((e) => (
              <li key={`${e.company}-${e.title}`}>
                <strong>{e.title}</strong> — {e.company}, {e.location}{" "}
                <span className="muted">· {e.period}</span>
              </li>
            ))}
          </ul>
        </section>
        <section aria-labelledby="education-title">
          <h2 id="education-title">{ui.experience.education}</h2>
          <ul className="plain-list">
            {experience.education.map((e) => (
              <li key={e.program}>
                <strong>{e.program}</strong> — {e.school}{" "}
                <span className="muted">· {e.period}</span>
              </li>
            ))}
          </ul>
        </section>
      </div>
    </section>
  );
}
