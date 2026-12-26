// The pictures and drawings of project pages, in the production build.
import { expect, test } from "@playwright/test";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const url = (appPath: string) =>
  `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${appPath}`;

for (const page of [
  "/projects",
  "/projects/ntnrt",
  "/fr/projects/factualreport-platform",
]) {
  test(`every picture of ${page} loads`, async ({ page: tab }) => {
    await tab.goto(url(page));
    const pictures = tab.locator("main img");
    const count = await pictures.count();
    expect(count).toBeGreaterThan(0);
    for (let i = 0; i < count; i++) {
      const picture = pictures.nth(i);
      await picture.scrollIntoViewIfNeeded();
      await expect
        .poll(() =>
          picture.evaluate((img: HTMLImageElement) => img.naturalWidth),
        )
        .toBeGreaterThan(0);
    }
  });
}

test("the bars are as long as their values say", async ({ page }) => {
  await page.goto(url("/projects/ntnrt"));
  const bars = await page
    .locator(".bars dd")
    .evaluateAll((all) =>
      all.map((dd) => [
        Number(dd.querySelector(".bars__value")?.textContent),
        dd.querySelector(".bars__bar")?.getBoundingClientRect().width ?? 0,
      ]),
    );
  expect(bars.length).toBe(4);
  const longest = Math.max(...bars.map(([, width = 0]) => width));
  const most = Math.max(...bars.map(([value = 0]) => value));
  expect(longest).toBeGreaterThan(100);
  for (const [value = 0, width = 0] of bars)
    expect(width / longest).toBeCloseTo(value / most, 1);
});
