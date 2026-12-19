// Changing language (EN ⇄ FR in the header) keeps the reader's place: the
// other version opens on the same element, at the same spot, instead of at
// the top (app/components/keepPlace.ts). Against the production build, like
// the rest of this suite.
import { expect, test, type Page } from "@playwright/test";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const url = (appPath: string) =>
  `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${appPath}`;

/** The page's reading line: where anchor links put a heading. */
const readingLine = (page: Page) =>
  page.evaluate(() =>
    parseFloat(
      getComputedStyle(document.documentElement).scrollPaddingTop || "0",
    ),
  );

/** The element's top, in pixels from the top of the viewport. */
const topOf = (page: Page, id: string) =>
  page.evaluate(
    (target) =>
      document.getElementById(target)?.getBoundingClientRect().top ?? NaN,
    id,
  );

/** How far the reading line is from `from`'s top to `to`'s top (0 to 1). */
const fractionBetween = (page: Page, from: string, to: string) =>
  page.evaluate(
    ({ first, second }) => {
      const topOfId = (id: string) => {
        const element = document.getElementById(id);
        if (!element) throw new Error(`no #${id}`);
        return element.getBoundingClientRect().top;
      };
      const line = parseFloat(
        getComputedStyle(document.documentElement).scrollPaddingTop || "0",
      );
      const top = topOfId(first);
      return (line - top) / (topOfId(second) - top);
    },
    { first: from, second: to },
  );

const scrollY = (page: Page) => page.evaluate(() => window.scrollY);

/** Opens a page, waits for hydration, and scrolls to `id` plus `extra` px. */
async function readAt(page: Page, appPath: string, id: string, extra = 0) {
  await page.goto(url(appPath), { waitUntil: "load" });
  // The click handler exists once React has hydrated the header.
  await expect(page.locator("html")).toHaveAttribute("lang", /./);
  await page.waitForFunction(() =>
    Object.keys(document.querySelector("a.locale-switch") ?? {}).some((key) =>
      key.startsWith("__reactProps"),
    ),
  );
  await page.evaluate(
    ({ target, by }) => {
      const element = document.getElementById(target);
      if (!element) throw new Error(`no #${target}`);
      const line = parseFloat(
        getComputedStyle(document.documentElement).scrollPaddingTop || "0",
      );
      window.scrollTo({
        top: element.getBoundingClientRect().top + window.scrollY - line + by,
        behavior: "instant",
      });
    },
    { target: id, by: extra },
  );
}

/** Clicks the language link and waits for the other version. */
async function switchLanguage(page: Page, to: "en" | "fr", appPath: string) {
  await page.locator("a.locale-switch").click();
  const expected = to === "fr" ? `/fr${appPath}` : appPath;
  await expect(page).toHaveURL(
    new RegExp(`${BASE_PATH.replace(/\/$/, "")}${expected}$`),
  );
  await expect(page.locator("html")).toHaveAttribute("lang", new RegExp(to));
}

test.describe("Language switch keeps the reader's place", () => {
  test("a README heading under the header stays under the header", async ({
    page,
  }) => {
    const path = "/pipelines/devops/startup";
    await readAt(page, path, "6-one-time-setup");
    const line = await readingLine(page);
    expect(
      Math.abs((await topOf(page, "6-one-time-setup")) - line),
    ).toBeLessThan(2);

    await switchLanguage(page, "fr", path);
    await expect
      .poll(async () =>
        Math.abs((await topOf(page, "6-one-time-setup")) - line),
      )
      .toBeLessThan(2);
    // Nothing moves it afterwards (ScrollRestoration, late layout).
    await page.waitForTimeout(500);
    expect(
      Math.abs((await topOf(page, "6-one-time-setup")) - line),
    ).toBeLessThan(2);
  });

  test("the line stays inside the same role, translated text and all", async ({
    page,
  }) => {
    // Half-way into the second role: its French text has another length.
    await readAt(page, "/experience", "role-ia-principal", 150);
    const before = await fractionBetween(
      page,
      "role-ia-principal",
      "role-bell",
    );
    expect(before).toBeGreaterThan(0);
    expect(before).toBeLessThan(1);

    await switchLanguage(page, "fr", "/experience");
    const after = await fractionBetween(page, "role-ia-principal", "role-bell");
    expect(Math.abs(after - before)).toBeLessThan(0.01);
  });

  test("there and back lands where the reader started", async ({ page }) => {
    const path = "/infrastructure/devsecops/enterprise";
    await readAt(page, path, "files", 300);
    const start = await scrollY(page);

    await switchLanguage(page, "fr", path);
    await switchLanguage(page, "en", path);
    expect(Math.abs((await scrollY(page)) - start)).toBeLessThan(2);
  });

  test("at the top of the page, the other version opens at the top", async ({
    page,
  }) => {
    await page.goto(url("/skills"), { waitUntil: "load" });
    await switchLanguage(page, "fr", "/skills");
    expect(await scrollY(page)).toBe(0);
  });

  test("Back returns to the exact position on the first version", async ({
    page,
  }) => {
    const path = "/pipelines/mlops/enterprise";
    await readAt(page, path, "readme", 420);
    const start = await scrollY(page);

    await switchLanguage(page, "fr", path);
    await page.goBack();
    await expect(page).toHaveURL(new RegExp(`${path}$`));
    await expect.poll(() => scrollY(page)).toBe(start);
  });

  test("from the keyboard, the language link keeps the place too", async ({
    page,
  }) => {
    const path = "/pipelines/devops/startup";
    await readAt(page, path, "6-one-time-setup");
    const line = await readingLine(page);
    await page.locator("a.locale-switch").focus();
    await page.keyboard.press("Enter");
    await expect(page).toHaveURL(/\/fr\/pipelines\/devops\/startup$/);
    await expect
      .poll(async () =>
        Math.abs((await topOf(page, "6-one-time-setup")) - line),
      )
      .toBeLessThan(2);
  });
});

// The page's scroll padding keeps headings clear of the sticky header, but
// browsers applied it to the header's own links as well: focusing one
// scrolled the page although the header was in view (app.css).
test.describe("Focusing a header link does not scroll the page", () => {
  for (const selector of ["a.locale-switch", "a.brand", ".site-nav a"]) {
    test(`${selector} on a wide screen`, async ({ page }) => {
      await readAt(page, "/pipelines/devops/startup", "6-one-time-setup");
      const before = await scrollY(page);
      await page.evaluate((target) => {
        document.querySelector<HTMLElement>(target)?.focus();
      }, selector);
      expect(await scrollY(page)).toBe(before);
    });
  }

  test("on a phone, focus still brings the scrolled-away header back", async ({
    page,
  }) => {
    await page.setViewportSize({ width: 390, height: 844 });
    await readAt(page, "/pipelines/devops/startup", "6-one-time-setup");
    await page.evaluate(() => {
      document.querySelector<HTMLElement>("a.locale-switch")?.focus();
    });
    await expect(page.locator("a.locale-switch")).toBeInViewport();
  });
});
