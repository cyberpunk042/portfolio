import { Link } from "react-router";
import { Tags } from "./Tags";

export interface CatalogCardProps {
  tier: string;
  title: string;
  summary: string;
  stack: string[];
  /** Tier label shown in the badge. */
  eyebrow: string;
  /** Size of the example, e.g. "16 controls · 12 jobs". */
  detail: string;
  to: string;
  stackLabel: string;
}

/** One pipeline or infrastructure stack in a catalogue grid. */
export function CatalogCard(props: CatalogCardProps) {
  return (
    <article className="card project-card pipeline-card">
      <p className="eyebrow">
        <span className={`badge badge--tier-${props.tier}`}>
          {props.eyebrow}
        </span>
        <span>{props.detail}</span>
      </p>
      <h3>
        <Link to={props.to} className="card__link">
          {props.title}
        </Link>
      </h3>
      <p>{props.summary}</p>
      <Tags items={props.stack.slice(0, 6)} label={props.stackLabel} />
    </article>
  );
}
