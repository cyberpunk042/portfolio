import { IDENTITY } from "../content/identity";
import { useLocale } from "../i18n/use-locale";

export function SiteFooter() {
  const { ui } = useLocale();
  return (
    <footer className="site-footer">
      <div className="container site-footer__inner">
        <p>
          © {IDENTITY.name} ·{" "}
          <a href={`mailto:${IDENTITY.email}`}>{IDENTITY.email}</a>
        </p>
        <p className="muted">
          {ui.footer.builtWith} ·{" "}
          <a href={IDENTITY.repo} rel="noreferrer">
            {ui.footer.source}
          </a>
        </p>
      </div>
    </footer>
  );
}
