import { describe, expect, it } from "vitest";

/**
 * Mirrors the normalisation in site.config.ts (which reads env at import
 * time, so it cannot be re-imported per case). The implementation must stay
 * in sync with these cases.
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

describe("site origin normalisation", () => {
  it("forces https for github.io hosts even when reported as http", () => {
    // The Pages API reports this repository's origin as
    // "http://cyberpunk042.github.io"; the site is only served over https.
    expect(normaliseOrigin("http://cyberpunk042.github.io")).toBe(
      "https://cyberpunk042.github.io",
    );
  });

  it("adds https to a scheme-less origin", () => {
    expect(normaliseOrigin("cyberpunk042.github.io")).toBe(
      "https://cyberpunk042.github.io",
    );
  });

  it("keeps https for github.io hosts reported with it", () => {
    expect(normaliseOrigin("https://cyberpunk042.github.io")).toBe(
      "https://cyberpunk042.github.io",
    );
  });

  it("strips trailing slashes so concatenation never doubles them", () => {
    expect(normaliseOrigin("https://example.com/")).toBe("https://example.com");
    expect(normaliseOrigin("example.com///")).toBe("https://example.com");
  });

  it("honours an explicit scheme on a custom domain (CNAME)", () => {
    // On a custom domain the operator controls TLS; do not second-guess it.
    expect(normaliseOrigin("http://jeanfortin.dev")).toBe(
      "http://jeanfortin.dev",
    );
    expect(normaliseOrigin("https://jeanfortin.dev")).toBe(
      "https://jeanfortin.dev",
    );
  });

  it("adds https to a scheme-less custom domain", () => {
    expect(normaliseOrigin("jeanfortin.dev")).toBe("https://jeanfortin.dev");
  });

  it("does not rewrite a non-github.io http origin", () => {
    expect(normaliseOrigin("http://localhost:4173")).toBe(
      "http://localhost:4173",
    );
  });
});
