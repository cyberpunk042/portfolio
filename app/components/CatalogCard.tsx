import { Fragment } from "react";
import { Link } from "react-router";
import { Tags } from "./Tags";
import { useCardLink } from "./useCardLink";

export interface CatalogCardProps {
  tier: string;
  /** Tier name in the badge, e.g. "Scale-up". */
  tierLabel: string;
  /** Who the tier is for, e.g. "15–150 engineers". */
  team: string;
  /** What the example is: ["GitHub Actions pipeline", "10 jobs", "14 controls"]. */
  kind: string[];
  title: string;
  /** The problem it solves, and for whom. */
  why: string;
  /** How it works. */
  summary: string;
  stack: string[];
  to: string;
  /** Visible call to action, e.g. "Open the pipeline". */
  cta: string;
  labels: { why: string; how: string; stack: string };
}

/**
 * One pipeline or infrastructure stack in a catalogue grid. Read top to
 * bottom it answers: for whom (size and team), what it is (kind and title),
 * why it exists, how it works, and with what. The heading link is the one
 * link and tab stop; a click anywhere else on the card follows it, and the
 * text stays selectable (useCardLink). The call to action only shows where
 * the card leads.
 */
export function CatalogCard(props: CatalogCardProps) {
  const { link, card } = useCardLink<HTMLElement>();
  return (
    <article className="card project-card catalog-card" {...card}>
      <p className="catalog-card__who">
        <span className={`badge badge--tier-${props.tier}`}>
          {props.tierLabel}
        </span>{" "}
        <span>{props.team}</span>
      </p>
      <h3>
        <Link ref={link} to={props.to} className="card__link">
          {props.title}
        </Link>
      </h3>
      <p className="catalog-card__kind">
        {props.kind.map((part, index) => (
          <Fragment key={part}>
            {index > 0 ? " · " : null}
            <span>{part}</span>
          </Fragment>
        ))}
      </p>
      <dl className="catalog-card__body">
        <div className="catalog-card__why">
          <dt>{props.labels.why}</dt>
          <dd>{props.why}</dd>
        </div>
        <div>
          <dt>{props.labels.how}</dt>
          <dd>{props.summary}</dd>
        </div>
      </dl>
      <Tags items={props.stack.slice(0, 6)} label={props.labels.stack} />
      <p className="catalog-card__cta" aria-hidden="true">
        {props.cta} →
      </p>
    </article>
  );
}
