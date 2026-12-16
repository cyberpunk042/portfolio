import { Link } from "react-router";
import type { Locale } from "../content/types";
import { count, UI } from "../i18n/ui";
import { pipelinePath } from "../routes.manifest";
import { Tags } from "./Tags";

export interface PipelineCardProps {
  discipline: string;
  tier: string;
  title: string;
  summary: string;
  stack: string[];
  controls: number;
  jobs: number;
  eyebrow: string;
}

export function PipelineCard(props: PipelineCardProps & { locale: Locale }) {
  const ui = UI[props.locale].catalog;
  return (
    <article className="card project-card pipeline-card">
      <p className="eyebrow">
        <span className={`badge badge--tier-${props.tier}`}>
          {props.eyebrow}
        </span>
        <span>
          {props.controls} {ui.controls.toLowerCase()} ·{" "}
          {count(props.jobs, ui.jobs)}
        </span>
      </p>
      <h3>
        <Link
          to={pipelinePath(props.locale, props.discipline, props.tier)}
          className="card__link"
        >
          {props.title}
        </Link>
      </h3>
      <p>{props.summary}</p>
      <Tags items={props.stack.slice(0, 6)} label={ui.stack} />
    </article>
  );
}
