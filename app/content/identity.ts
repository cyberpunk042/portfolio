/**
 * Locale-independent public identity. Kept small and bundled client-side
 * because the header, footer and 404 page need it on every route.
 *
 * Deliberately NOT published: phone number (present on the CV, but a public
 * static site is indexed and scraped; recruiters can request it by email).
 */
export const IDENTITY = {
  name: "Jean Fortin-Moreau",
  initials: "JFM",
  email: "jfortin-moreau@outlook.com",
  github: "https://github.com/cyberpunk042",
  githubHandle: "cyberpunk042",
  /** Source repository of this site. */
  repo: "https://github.com/cyberpunk042/portfolio",
} as const;
