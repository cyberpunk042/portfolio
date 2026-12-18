// The "On this page" list marks the section being read (UX-3), also after the
// catalogue switcher opened the page. Many READMEs share one outline, so the
// next page can have exactly the same heading ids as the last: the marker
// must follow the headings now on the page, not those of the page before.
// Against the production build, like the rest of this suite.
import { expect, test, type Page } from "@playwright/test";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const url = (appPath: string) =>
  `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${appPath}`;

const tocIds = (page: Page) =>
  page.$$eval("nav.page-toc a", (links) =>
    links.map((a) => a.getAttribute("href")),
  );

/** Clicks an entry of the contents list; it must become the marked one. */
async function followEntry(page: Page, id: string) {
  await page.locator(`nav.page-toc a[href="#${id}"]`).click();
  await expect(page).toHaveURL(new RegExp(`#${id}$`));
  await expect(
    page.locator(`nav.page-toc a[aria-current="location"][href="#${id}"]`),
  ).toBeVisible();
}

const SECTIONS = [
  "3-resource-walkthrough",
  "6-one-time-setup",
  "2-infrastructure-at-a-glance",
] as const;

test.describe("contents list marks the section being read", () => {
  test("on a page opened directly", async ({ page }) => {
    await page.goto(url("/infrastructure/devops/startup"), {
      waitUntil: "load",
    });
    for (const id of SECTIONS) await followEntry(page, id);
  });

  test("after the switcher opened a page with the same outline", async ({
    page,
  }) => {
    await page.goto(url("/infrastructure/devops/startup"), {
      waitUntil: "load",
    });
    const before = await tocIds(page);
    await page
      .locator('nav.switcher a[href$="/infrastructure/devsecops/startup"]')
      .click();
    await expect(page).toHaveURL(/\/infrastructure\/devsecops\/startup$/);
    // The case this guards: the two pages list the very same headings.
    expect(await tocIds(page)).toEqual(before);
    for (const id of SECTIONS) await followEntry(page, id);
  });
});
