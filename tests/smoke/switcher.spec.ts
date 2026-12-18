// The catalogue switcher keeps the reader's place: choosing another example
// in the side rail opens it on the section being read, not at the top
// (app/components/carrySection.ts). Against the production build, like the
// rest of this suite.
import { expect, test, type Page } from "@playwright/test";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const url = (appPath: string) =>
  `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${appPath}`;

/** Opens a page on a section and waits until the contents list marks it. */
async function readSection(page: Page, appPath: string, id: string) {
  await page.goto(url(`${appPath}#${id}`), { waitUntil: "load" });
  await expect(
    page.locator(`nav.page-toc a[aria-current="location"][href="#${id}"]`),
  ).toBeVisible();
}

/** Clicks the switcher cell of another example and waits for its page. */
async function switchTo(page: Page, appPath: string) {
  await page.locator(`nav.switcher a[href$="${appPath}"]`).click();
  await expect(page).toHaveURL(new RegExp(`${appPath}$`));
}

/** The element's top, in pixels from the top of the viewport. */
const topOf = (page: Page, id: string) =>
  page.evaluate(
    (target) => document.getElementById(target)?.getBoundingClientRect().top,
    id,
  );

/** Asserts the section sits just under the sticky header, and stays there. */
async function expectAtTop(page: Page, id: string) {
  await expect.poll(() => topOf(page, id)).toBeGreaterThanOrEqual(0);
  await expect.poll(() => topOf(page, id)).toBeLessThan(160);
  // Nothing above it moves afterwards (diagrams, fonts): still in place.
  await page.waitForTimeout(800);
  expect(await topOf(page, id)).toBeLessThan(160);
  await expect(
    page.locator(`nav.page-toc a[aria-current="location"][href="#${id}"]`),
  ).toBeVisible();
}

test.describe("catalogue switcher keeps the reader's place", () => {
  test("pipelines: the same section on another example", async ({ page }) => {
    await readSection(page, "/pipelines/devops/startup", "6-one-time-setup");
    await switchTo(page, "/pipelines/mlops/scaleup");
    await expectAtTop(page, "6-one-time-setup");
  });

  test("pipelines: a section worded differently, by its number", async ({
    page,
  }) => {
    await readSection(page, "/pipelines/devops/startup", "4-security-model");
    await switchTo(page, "/pipelines/devsecops/startup");
    await expectAtTop(page, "4-security-of-the-pipeline-itself");
  });

  test("pipelines: a README with its own outline opens on the explanation", async ({
    page,
  }) => {
    await readSection(
      page,
      "/pipelines/devops/startup",
      "3-job-by-job-walkthrough",
    );
    await switchTo(page, "/pipelines/devsecops/enterprise");
    await expectAtTop(page, "readme");
  });

  test("infrastructure: the same section on another stack", async ({
    page,
  }) => {
    await readSection(
      page,
      "/infrastructure/devops/startup",
      "4-security-model",
    );
    await switchTo(page, "/infrastructure/mlops/enterprise");
    await expectAtTop(page, "4-security-model");
  });

  test("from the top of the page, the next page opens at the top", async ({
    page,
  }) => {
    await page.goto(url("/pipelines/devops/startup"), { waitUntil: "load" });
    await switchTo(page, "/pipelines/devops/scaleup");
    expect(await page.evaluate(() => window.scrollY)).toBe(0);
  });

  test("Back returns to where the reader was", async ({ page }) => {
    await readSection(page, "/pipelines/devops/startup", "7-operating-it");
    const before = await page.evaluate(() => window.scrollY);
    await switchTo(page, "/pipelines/devops/enterprise");
    await expectAtTop(page, "7-operating-it");
    await page.goBack();
    await expect(page).toHaveURL(
      /\/pipelines\/devops\/startup#7-operating-it$/,
    );
    // React Router restores the saved position once the page is back.
    await expect
      .poll(() => page.evaluate((y) => Math.abs(window.scrollY - y), before))
      .toBeLessThan(5);
  });
});
