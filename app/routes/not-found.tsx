import { Link } from "react-router";
import { useLocale } from "../i18n/use-locale";
import { pagePath } from "../routes.manifest";

/**
 * Catch-all. Never prerendered: reached only through 404.html (the SPA
 * fallback) when GitHub Pages has no file for the requested path.
 */
export default function NotFound() {
  const { locale, ui } = useLocale();
  return (
    <section className="page">
      <title>{ui.notFound.title}</title>
      <meta name="robots" content="noindex" />
      <p className="eyebrow">404</p>
      <h1>{ui.notFound.title}</h1>
      <p className="lead">{ui.notFound.text}</p>
      <p>
        <Link to={pagePath("home", locale)} className="button button--primary">
          {ui.notFound.home}
        </Link>
      </p>
    </section>
  );
}
