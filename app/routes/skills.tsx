import { Tags } from "../components/Tags";
import { pageContext } from "../content/index.server";
import { UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import type { Route } from "./+types/skills";

export function loader({ request }: Route.LoaderArgs) {
  const { locale, content, seo } = pageContext(request);
  return { locale, seo, skills: content.skills };
}

export function meta({ loaderData }: Route.MetaArgs) {
  return pageMeta({
    title: UI[loaderData.locale].nav.skills,
    description: loaderData.skills.intro,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function Skills({ loaderData }: Route.ComponentProps) {
  const { locale, skills } = loaderData;
  const ui = UI[locale];
  return (
    <section className="page">
      <h1>{ui.nav.skills}</h1>
      <p className="lead">{skills.intro}</p>
      <div className="grid grid--3 section">
        {skills.groups.map((group) => (
          <section
            key={group.id}
            className="card"
            aria-labelledby={`skills-${group.id}`}
          >
            <h2 id={`skills-${group.id}`} className="card__title">
              {group.name}
            </h2>
            <Tags items={group.items} />
          </section>
        ))}
      </div>
    </section>
  );
}
