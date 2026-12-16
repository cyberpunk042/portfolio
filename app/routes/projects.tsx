import { ProjectCard } from "../components/ProjectCard";
import { pageContext } from "../content/index.server";
import type { ProjectKind } from "../content/types";
import { UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import type { Route } from "./+types/projects";

export function loader({ request }: Route.LoaderArgs) {
  const { locale, content, seo } = pageContext(request);
  return {
    locale,
    seo,
    intro: content.projects.intro,
    items: content.projects.items.map(({ body: _body, ...summary }) => summary),
  };
}

export function meta({ loaderData }: Route.MetaArgs) {
  return pageMeta({
    title: UI[loaderData.locale].nav.projects,
    description: loaderData.intro,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

const GROUPS: ProjectKind[] = ["open-source", "professional"];

export default function Projects({ loaderData }: Route.ComponentProps) {
  const { locale, intro, items } = loaderData;
  const ui = UI[locale];
  return (
    <section className="page">
      <h1>{ui.nav.projects}</h1>
      <p className="lead">{intro}</p>
      {GROUPS.map((kind) => (
        <section
          key={kind}
          className="section"
          aria-labelledby={`group-${kind}`}
        >
          <h2 id={`group-${kind}`}>
            {kind === "open-source"
              ? ui.projects.openSource
              : ui.projects.professional}
          </h2>
          <div className="grid grid--2">
            {items
              .filter((p) => p.kind === kind)
              .map((p) => (
                <ProjectCard key={p.slug} project={p} locale={locale} />
              ))}
          </div>
        </section>
      ))}
    </section>
  );
}
