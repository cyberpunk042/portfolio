// A stack's tutorial page (routes/tutorial.tsx): reached from the stack and
// from its pipeline, its links to the stack's README and files land on the
// stack's page, and the switcher moves between tutorials.
import { expect, test } from "@playwright/test";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const base = BASE_PATH.replace(/\/$/, "");
const url = (appPath: string) => `${ORIGIN}${base}${appPath}`;

test("the stack and the pipeline link to the tutorial", async ({ page }) => {
  await page.goto(url("/infrastructure/devops/startup"), { waitUntil: "load" });
  await page
    .getByRole("link", { name: /Tutorial: set it up step by step/ })
    .click();
  await expect(page).toHaveURL(/\/infrastructure\/devops\/startup\/tutorial$/);
  await expect(page.locator("h1")).toContainText("Tutorial");
  await expect(
    page.getByRole("heading", { name: "Appendix: every variable and secret" }),
  ).toBeVisible();

  await page.goto(url("/fr/pipelines/llmops/enterprise"), {
    waitUntil: "load",
  });
  await page.getByRole("link", { name: /Tutoriel : la mise en place/ }).click();
  await expect(page).toHaveURL(
    /\/fr\/infrastructure\/llmops\/enterprise\/tutorial$/,
  );
  // Written in English: the French page says so.
  await expect(page.locator(".callout--info")).toContainText("anglais");
});

test("a link to the stack's README leaves the tutorial for the stack's page", async ({
  page,
}) => {
  await page.goto(url("/infrastructure/llmops/enterprise/tutorial"), {
    waitUntil: "load",
  });
  const toReadme = page
    .locator(
      "#tutorial .markdown a[href*='/infrastructure/llmops/enterprise#']",
    )
    .first();
  const href = await toReadme.getAttribute("href");
  expect(href).toMatch(/\/infrastructure\/llmops\/enterprise#[\w-]+$/);
  await toReadme.click();
  await expect(page).toHaveURL(/\/infrastructure\/llmops\/enterprise#[\w-]+$/);
  const id = decodeURIComponent(new URL(page.url()).hash.slice(1));
  await expect(page.locator(`[id="${id}"]`)).toBeAttached();
});

test("the switcher moves to another stack's tutorial", async ({ page }) => {
  await page.goto(url("/infrastructure/devops/startup/tutorial"), {
    waitUntil: "load",
  });
  await page
    .locator(`.pipeline-rail a[href$="/infrastructure/mlops/scaleup/tutorial"]`)
    .first()
    .click();
  await expect(page).toHaveURL(/\/infrastructure\/mlops\/scaleup\/tutorial$/);
});
