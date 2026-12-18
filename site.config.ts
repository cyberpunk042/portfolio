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
 * Graph URLs. `actions/configure-pages` reports its `origin` output without
 * a scheme (e.g. "cyberpunk042.github.io"), so a scheme-less value is
 * normalised to https — the only scheme GitHub Pages serves on — instead of
 * being concatenated verbatim into every absolute URL.
 */
function normaliseOrigin(origin: string): string {
  const trimmed = origin.replace(/\/+$/, "");
  return /^https?:\/\//.test(trimmed) ? trimmed : `https://${trimmed}`;
}

export const SITE_ORIGIN = normaliseOrigin(
  process.env.PORTFOLIO_SITE_ORIGIN ?? "https://cyberpunk042.github.io",
);
