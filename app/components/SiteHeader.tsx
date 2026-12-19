import { useEffect, useRef } from "react";
import { Link, NavLink, useLocation, useNavigate } from "react-router";
import { IDENTITY } from "../content/identity";
import { useLocale } from "../i18n/use-locale";
import { PLACE_KEY, readPlace } from "./keepPlace";
import { pagePath, switchLocalePath, type PageKey } from "../routes.manifest";

const NAV: Exclude<PageKey, "home">[] = [
  "pipelines",
  "infrastructure",
  "projects",
  "experience",
  "skills",
  "contact",
];

/**
 * On small screens the links form one horizontally scrollable row (UX-7):
 * nothing is hidden behind a menu button, no JavaScript is needed to reach
 * a link, and keyboard focus scrolls a link into view natively. JavaScript
 * only adds the edge fade when the row overflows and brings the current
 * page's link into view.
 */
function useScrollableRow(pathname: string) {
  const ref = useRef<HTMLUListElement>(null);
  useEffect(() => {
    const row = ref.current;
    if (!row) return;
    const update = () => {
      const before = row.scrollLeft > 1;
      const after = row.scrollLeft + row.clientWidth < row.scrollWidth - 1;
      row.dataset.fade =
        before && after ? "both" : before ? "start" : after ? "end" : "none";
    };
    const active = row.querySelector<HTMLElement>("a.active");
    if (active) {
      const left = active.offsetLeft - row.offsetLeft;
      if (left + active.offsetWidth > row.scrollLeft + row.clientWidth) {
        row.scrollLeft = left - (row.clientWidth - active.offsetWidth) / 2;
      }
    }
    update();
    row.addEventListener("scroll", update, { passive: true });
    window.addEventListener("resize", update, { passive: true });
    return () => {
      row.removeEventListener("scroll", update);
      window.removeEventListener("resize", update);
    };
  }, [pathname]);
  return ref;
}

export function SiteHeader() {
  const { locale, ui } = useLocale();
  const { pathname } = useLocation();
  const other = locale === "en" ? "fr" : "en";
  const row = useScrollableRow(pathname);
  const navigate = useNavigate();
  const localePath = switchLocalePath(pathname, other);

  // The other language opens on the same place in the page (keepPlace.ts).
  // Without JavaScript, or opened in a new tab, it stays a plain link.
  const keepPlace = (event: React.MouseEvent) => {
    if (event.defaultPrevented || event.button !== 0) return;
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey)
      return;
    const place = readPlace(document);
    if (!place) return;
    event.preventDefault();
    // The new page scrolls itself; without preventScrollReset,
    // <ScrollRestoration> would send it back to the top afterwards.
    void navigate(localePath, {
      state: { [PLACE_KEY]: place },
      preventScrollReset: true,
    });
  };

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
          <ul ref={row}>
            {NAV.map((page) => (
              <li key={page}>
                <NavLink to={pagePath(page, locale)}>{ui.nav[page]}</NavLink>
              </li>
            ))}
          </ul>
        </nav>
        <Link
          to={localePath}
          onClick={keepPlace}
          className="locale-switch"
          hrefLang={other}
          lang={other}
          aria-label={ui.switchLocale.ariaLabel}
        >
          {ui.switchLocale.short}
        </Link>
      </div>
    </header>
  );
}
