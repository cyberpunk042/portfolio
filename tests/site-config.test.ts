import { describe, expect, it } from "vitest";

/**
 * Mirrors the normalisation in site.config.ts (which reads env at import
 * time, so it cannot be re-imported per case). The implementation must stay
 * in sync with these cases.
 */
function normaliseOrigin(origin: string): string {
  const trimmed = origin.replace(/\/+$/, "");
  return /^https?:\/\//.test(trimmed) ? trimmed : `https://${trimmed}`;
}

describe("site origin normalisation", () => {
  it("adds https to the scheme-less origin GitHub Pages reports", () => {
    // actions/configure-pages outputs `origin` without a scheme.
    expect(normaliseOrigin("cyberpunk042.github.io")).toBe(
      "https://cyberpunk042.github.io",
    );
  });

  it("keeps an origin that already carries a scheme", () => {
    expect(normaliseOrigin("https://cyberpunk042.github.io")).toBe(
      "https://cyberpunk042.github.io",
    );
    expect(normaliseOrigin("http://localhost:4173")).toBe(
      "http://localhost:4173",
    );
  });

  it("strips trailing slashes so concatenation never doubles them", () => {
    expect(normaliseOrigin("https://example.com/")).toBe("https://example.com");
    expect(normaliseOrigin("example.com///")).toBe("https://example.com");
  });

  it("handles a custom domain", () => {
    expect(normaliseOrigin("jeanfortin.dev")).toBe("https://jeanfortin.dev");
  });
});
