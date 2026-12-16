import { Link, NavLink, useLocation } from "react-router";
import { IDENTITY } from "../content/identity";
import { useLocale } from "../i18n/use-locale";
import { pagePath, switchLocalePath, type PageKey } from "../routes.manifest";

const NAV: Exclude<PageKey, "home">[] = [
  "pipelines",
  "projects",
  "experience",
  "skills",
  "contact",
];

export function SiteHeader() {
  const { locale, ui } = useLocale();
  const { pathname } = useLocation();
  const other = locale === "en" ? "fr" : "en";

  return (
    <header className="site-header">
      <div className="container site-header__inner">
        <Link
          to={pagePath("home", locale)}
          className="brand"
          aria-label={`${IDENTITY.name} — ${ui.homeLabel}`}
        >
          <span className="brand__mark" aria-hidden="true">
            {IDENTITY.initials}
          </span>
          <span className="brand__name">{IDENTITY.name}</span>
        </Link>
        <nav aria-label={ui.primaryNav} className="site-nav">
          <ul>
            {NAV.map((page) => (
              <li key={page}>
                <NavLink to={pagePath(page, locale)}>{ui.nav[page]}</NavLink>
              </li>
            ))}
          </ul>
          <Link
            to={switchLocalePath(pathname, other)}
            className="locale-switch"
            hrefLang={other}
            lang={other}
            aria-label={ui.switchLocale.ariaLabel}
          >
            {ui.switchLocale.short}
          </Link>
        </nav>
      </div>
    </header>
  );
}
