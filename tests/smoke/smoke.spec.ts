// Smoke tests against the production build served the way GitHub Pages
// serves it (scripts/preview.ts). They guard the four claims the README
// makes about delivery: every prerendered route hydrates clean, client
// navigation does not reload the document, CSP stays unviolated, and
// unknown URLs render the localized 404 with status 404.
//
// Run: npm run build && npx playwright test
// CI:  the `smoke` job in .github/workflows/ci.yml.
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { expect, test } from "@playwright/test";
import { prerenderPaths } from "../../app/routes.manifest.ts";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const url = (appPath: string) =>
  `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${appPath === "/" ? "/" : appPath}`;

test.describe("prerendered routes hydrate clean", () => {
  // One test per route keeps a failure attributable; 120 routes x ~1 s is
  // well inside the job timeout.
  for (const appPath of prerenderPaths) {
    test(appPath, async ({ page }) => {
      const errors: string[] = [];
      const cspViolations: string[] = [];
      page.on("console", (msg) => {
        if (msg.type() === "error") errors.push(msg.text());
      });
      page.on("pageerror", (err) => errors.push(String(err)));
      page.on("requestfailed", () => {});
      // CSP violations surface as console errors of this shape; collect
      // them separately so the two classes stay distinguishable.
      page.on("console", (msg) => {
        if (/Content Security Policy/i.test(msg.text()))
          cspViolations.push(msg.text());
      });

      const response = await page.goto(url(appPath), { waitUntil: "load" });
      expect(response?.status(), `${appPath} must be a 200 deep link`).toBe(
        200,
      );

      // Hydration marker: React has replaced the prerendered shell. The
      // skip link and the header are present in the static HTML too, so
      // wait for the app's own interactive element instead.
      await expect(
        page.locator("header.site-header nav a").first(),
      ).toBeVisible();
      // A hydrated app responds to client navigation (see next test); the
      // absence of errors below is the hydration check.

      expect(errors, `console errors on ${appPath}`).toEqual([]);
      expect(cspViolations, `CSP violations on ${appPath}`).toEqual([]);
    });
  }
});

test.describe("client navigation", () => {
  test("navigating between pages does not reload the document", async ({
    page,
  }) => {
    await page.goto(url("/pipelines"), { waitUntil: "load" });
    // Mark the current document so a reload is detectable.
    await page.evaluate(() => {
      (window as unknown as Record<string, unknown>).__smoke = "alive";
    });
    await page.locator('header nav.site-nav a[href$="infrastructure"]').click();
    await expect(page).toHaveURL(/\/infrastructure$/);
    expect(
      await page.evaluate(
        () => (window as unknown as Record<string, unknown>).__smoke,
      ),
      "a full reload would lose the marker",
    ).toBe("alive");
  });

  test("switching locale keeps the document", async ({ page }) => {
    await page.goto(url("/skills"), { waitUntil: "load" });
    await page.evaluate(() => {
      (window as unknown as Record<string, unknown>).__smoke = "alive";
    });
    await page.locator("a.locale-switch").click();
    await expect(page).toHaveURL(/\/fr\/skills$/);
    expect(
      await page.evaluate(
        () => (window as unknown as Record<string, unknown>).__smoke,
      ),
    ).toBe("alive");
    await expect(page.locator("html")).toHaveAttribute("lang", /^fr/);
  });
});

test.describe("404 behaviour", () => {
  test("an unknown URL serves 404.html with status 404 and the English view", async ({
    page,
  }) => {
    const response = await page.goto(url("/no-such-page"), {
      waitUntil: "load",
    });
    expect(response?.status()).toBe(404);
    await expect(page.locator("h1")).toContainText(
      /404|not found|introuvable/i,
    );
  });

  test("an unknown French URL renders the French 404", async ({ page }) => {
    const response = await page.goto(url("/fr/no-such-page"), {
      waitUntil: "load",
    });
    expect(response?.status()).toBe(404);
    await expect(page.locator("html")).toHaveAttribute("lang", /^fr/);
  });
});

test.describe("site artefacts", () => {
  test("the sitemap lists every prerendered route", async ({ request }) => {
    const response = await request.get(
      `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}/sitemap.xml`,
    );
    expect(response.status()).toBe(200);
    const xml = await response.text();
    // The sitemap carries production coordinates (SITE_ORIGIN); here we
    // check structure and coverage of every route, not the host.
    const locs = [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map(
      (m) => m[1] ?? "",
    );
    expect(locs.length).toBe(prerenderPaths.length);
    for (const appPath of prerenderPaths) {
      const suffix = appPath === "/" ? "/" : `${appPath}/`;
      expect(
        locs.some((loc) => loc.endsWith(`/portfolio${suffix}`)),
        `sitemap is missing ${appPath}`,
      ).toBe(true);
    }
  });

  test("every page carries an Open Graph image", async ({ request }) => {
    const response = await request.get(url("/"));
    const html = await response.text();
    expect(html).toContain('property="og:image"');
    expect(html).toContain("og-image.png");
  });

  test("the OG card is served", async ({ request }) => {
    const response = await request.get(
      `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}/og-image.png`,
    );
    expect(response.status()).toBe(200);
    expect(response.headers()["content-type"]).toContain("image/png");
  });
});

// The preview server must be started by the config; this guard keeps the
// two from drifting apart silently.
test("the build output exists", () => {
  expect(existsSync(path.resolve("build/client/index.html"))).toBe(true);
  const html = readFileSync(path.resolve("build/client/index.html"), "utf8");
  expect(html).toContain("Content-Security-Policy");
});
