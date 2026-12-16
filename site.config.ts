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

/** Public origin of the deployed site, used for canonical and hreflang URLs. */
export const SITE_ORIGIN =
  process.env.PORTFOLIO_SITE_ORIGIN ?? "https://cyberpunk042.github.io";
