import { Link } from "react-router";
import type { Locale, Project } from "../content/types";
import { UI } from "../i18n/ui";
import { projectPath } from "../routes.manifest";
import { Tags } from "./Tags";
import { useCardLink } from "./useCardLink";
import { pictureUrl } from "./Visuals";

export type ProjectSummary = Omit<Project, "body">;

export function ProjectCard({
  project,
  locale,
}: {
  project: ProjectSummary;
  locale: Locale;
}) {
  const ui = UI[locale];
  const { link, card } = useCardLink<HTMLElement>();
  return (
    <article className="card project-card" {...card}>
      {project.cover ? (
        <img
          className="project-card__cover"
          src={pictureUrl(project.cover.file)}
          alt=""
          width={project.cover.width}
          height={project.cover.height}
          loading="lazy"
          decoding="async"
        />
      ) : null}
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
      <h3>
        <Link
          ref={link}
          to={projectPath(project.slug, locale)}
          className="card__link"
        >
          {project.title}
        </Link>
      </h3>
      <p>{project.summary}</p>
      <Tags items={project.tags.slice(0, 6)} label={ui.projects.stack} />
    </article>
  );
}
