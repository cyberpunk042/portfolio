import { Link, useMatches } from "react-router";
import { breadcrumbsOf } from "../lib/breadcrumbs";
import { useLocale } from "../i18n/use-locale";

/**
 * Site-wide breadcrumb trail, rendered by the layout before <main> so the
 * skip link bypasses it (GOV.UK Design System). Pages opt in by returning
 * `breadcrumbs` from their loader; top-level pages do not, because the header
 * already marks them as current.
 */
export function Breadcrumbs() {
  const { ui } = useLocale();
  const matches = useMatches();
  const trail = matches
    .map((m) => breadcrumbsOf(m.loaderData))
    .findLast((t) => t !== null);
  if (!trail) return null;

  return (
    <nav aria-label={ui.breadcrumb} className="breadcrumbs container">
      <ol>
        {trail.map((crumb) =>
          crumb.to === null ? (
            <li key="current">
              <span aria-current="page">{crumb.label}</span>
            </li>
          ) : (
            <li key={crumb.to}>
              <Link to={crumb.to}>{crumb.label}</Link>
            </li>
          ),
        )}
      </ol>
    </nav>
  );
}
