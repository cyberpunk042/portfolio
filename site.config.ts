/**
 * Deployment coordinates. GitHub Pages project sites are served from
 * https://<owner>.github.io/<repo>/, so every asset and route lives under
 * BASE_PATH. Override with PORTFOLIO_BASE_PATH (e.g. "/" for a custom domain
 * or a <owner>.github.io user site).
 */
const fromEnv = process.env.PORTFOLIO_BASE_PATH;

function normalise(base: string): string {
  const trimmed = base.replace(/^\/+|\/+$/g, "");
  return trimmed === "" ? "/" : `/${trimmed}/`;
}

export const BASE_PATH = normalise(fromEnv ?? "/portfolio/");

/**
 * Public origin of the deployed site, used for canonical, hreflang and Open
 * Graph URLs.
 *
 * `actions/configure-pages` reports its `origin` output from the Pages API,
 * which for this repository comes back as `http://cyberpunk042.github.io` —
 * an explicit but wrong scheme (the site is only ever served over https, and
 * the CSP already sends `upgrade-insecure-requests`). Passing that through
 * verbatim baked `http://` into every canonical, og:url, hreflang and sitemap
 * URL. So the scheme is now always forced to https for github.io hosts; an
 * explicit scheme is honoured only for a custom domain (CNAME), where the
 * operator controls TLS.
 */
function normaliseOrigin(origin: string): string {
  const trimmed = origin.replace(/\/+$/, "");
  const withScheme = /^https?:\/\//.test(trimmed)
    ? trimmed
    : `https://${trimmed}`;
  const host = withScheme.replace(/^https?:\/\//, "");
  if (host.endsWith(".github.io")) {
    return `https://${host}`;
  }
  return withScheme;
}

export const SITE_ORIGIN = normaliseOrigin(
  process.env.PORTFOLIO_SITE_ORIGIN ?? "https://cyberpunk042.github.io",
);
