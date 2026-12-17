import { Link } from "react-router";

interface PagerTarget {
  to: string;
  label: string;
  detail: string;
}

/**
 * End-of-page navigation for a pipeline page (UX-11).
 *
 * Follows the GOV.UK "pagination" block pattern: a labelled `nav`, each link
 * carries a direction ("Smaller tier") above its destination ("Startup"),
 * so a reader who has scrolled 25 screens never has to scroll back up to
 * move on. "Compare" and "Back to top" sit underneath.
 */
export function PipelinePager({
  label,
  previous,
  next,
  previousLabel,
  nextLabel,
  compare,
  backToTop,
}: {
  label: string;
  previous: PagerTarget | null;
  next: PagerTarget | null;
  previousLabel: string;
  nextLabel: string;
  compare: { to: string; label: string };
  backToTop: string;
}) {
  return (
    <nav className="pager" aria-label={label}>
      <ul className="pager__list">
        {previous ? (
          <li className="pager__item pager__item--previous">
            <Link to={previous.to} rel="prev" className="pager__link">
              <span className="pager__direction">← {previousLabel}</span>
              <span className="pager__title">{previous.label}</span>
              <span className="pager__detail">{previous.detail}</span>
            </Link>
          </li>
        ) : null}
        {next ? (
          <li className="pager__item pager__item--next">
            <Link to={next.to} rel="next" className="pager__link">
              <span className="pager__direction">{nextLabel} →</span>
              <span className="pager__title">{next.label}</span>
              <span className="pager__detail">{next.detail}</span>
            </Link>
          </li>
        ) : null}
      </ul>
      <p className="pager__extra">
        <Link to={compare.to}>{compare.label}</Link>
        {/* Plain anchor: #main has tabIndex=-1, so focus moves with the view. */}
        <a href="#main">↑ {backToTop}</a>
      </p>
    </nav>
  );
}
