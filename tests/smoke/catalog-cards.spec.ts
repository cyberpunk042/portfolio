// Catalogue cards say, before anything else, for whom an example is, what
// it is and why it exists (app/components/CatalogCard.tsx). Against the
// production build, like the rest of this suite.
import { expect, test, type Page } from "@playwright/test";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const url = (appPath: string) =>
  `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${appPath}`;

/** Waits until React has hydrated the page (the card handlers exist then). */
const hydrated = (page: Page) =>
  page.waitForFunction(() =>
    Object.keys(document.querySelector("a.locale-switch") ?? {}).some((key) =>
      key.startsWith("__reactProps"),
    ),
  );

const PAGES = [
  {
    path: "/pipelines",
    cards: 12,
    kind: /^GitHub Actions pipeline · \d+ jobs · \d+ controls$/,
    cta: "Open the pipeline →",
    why: "Why",
  },
  {
    path: "/infrastructure",
    cards: 12,
    kind: /^Terraform on (AWS|Google Cloud|Azure)( and GitHub)? · \d+ roots? · \d+ resource blocks$/,
    cta: "Open the stack →",
    why: "Why",
  },
  {
    path: "/pipelines/mlops",
    cards: 3,
    kind: /^GitHub Actions pipeline · /,
    cta: "Open the pipeline →",
    why: "Why",
  },
  {
    path: "/infrastructure/devsecops",
    cards: 3,
    kind: /^Terraform on AWS and GitHub · /,
    cta: "Open the stack →",
    why: "Why",
  },
  {
    path: "/fr/pipelines",
    cards: 12,
    kind: /^Pipeline GitHub Actions · \d+ tâches · \d+ contrôles$/,
    cta: "Ouvrir le pipeline →",
    why: "Pourquoi",
  },
  {
    path: "/fr/infrastructure",
    cards: 12,
    kind: /^Terraform sur (AWS|Google Cloud|Azure)( et GitHub)? · /,
    cta: "Ouvrir la pile →",
    why: "Pourquoi",
  },
] as const;

test.describe("Catalogue cards say for whom, what and why", () => {
  for (const page of PAGES) {
    test(page.path, async ({ page: browser }) => {
      await browser.goto(url(page.path), { waitUntil: "load" });
      const cards = browser.locator("article.catalog-card");
      await expect(cards).toHaveCount(page.cards);

      for (const card of await cards.all()) {
        // For whom: the size and its headcount, on one line.
        await expect(card.locator(".catalog-card__who")).toHaveText(
          /^\S.* (\d+–\d+|\d+\+) (engineers|ingénieurs)$/,
        );
        // What it is, right under the title.
        await expect(card.locator(".catalog-card__kind")).toHaveText(page.kind);
        // Why, first in the body, then how.
        const terms = card.locator(".catalog-card__body dt");
        await expect(terms.first()).toHaveText(page.why);
        await expect(card.locator(".catalog-card__why dd")).not.toBeEmpty();
        // One link per card (the heading); the call to action only shows it.
        await expect(card.locator("a")).toHaveCount(1);
        await expect(card.locator(".catalog-card__cta")).toHaveText(page.cta);
        await expect(card.locator(".catalog-card__cta")).toHaveAttribute(
          "aria-hidden",
          "true",
        );
      }
    });
  }

  test("a stack card lists what it builds, not Terraform versions", async ({
    page,
  }) => {
    await page.goto(url("/infrastructure"), { waitUntil: "load" });
    const tags = page.locator("article.catalog-card .tag");
    await expect(tags.first()).toBeVisible();
    for (const text of await tags.allTextContents()) {
      expect(text).not.toMatch(/^(?:Terraform|[\w-]+ provider) \d/);
    }
  });

  test("the whole card opens the example", async ({ page }) => {
    await page.goto(url("/pipelines"), { waitUntil: "load" });
    const card = page.locator("article.catalog-card").first();
    // The heading link covers the card, so a click on the call to action
    // lands on that link: click where it is drawn, as a person would.
    await card.locator(".catalog-card__cta").scrollIntoViewIfNeeded();
    const box = await card.locator(".catalog-card__cta").boundingBox();
    if (!box) throw new Error("call to action not drawn");
    await page.mouse.click(box.x + 10, box.y + box.height / 2);
    await expect(page).toHaveURL(/\/pipelines\/devops\/startup$/);
  });

  test("dragging across a card selects its text instead of opening it", async ({
    page,
  }) => {
    await page.goto(url("/pipelines"), { waitUntil: "load" });
    await hydrated(page);
    const why = page
      .locator("article.catalog-card .catalog-card__why dd")
      .first();
    await why.scrollIntoViewIfNeeded();
    const box = await why.boundingBox();
    if (!box) throw new Error("not drawn");
    await page.mouse.move(box.x + 2, box.y + 8);
    await page.mouse.down();
    await page.mouse.move(box.x + box.width - 10, box.y + 8, { steps: 6 });
    await page.mouse.up();

    expect(
      await page.evaluate(() => document.getSelection()?.toString() ?? ""),
    ).not.toBe("");
    await page.waitForTimeout(300);
    await expect(page).toHaveURL(/\/pipelines$/);
    // The selection toolbar works on card text too.
    await expect(page.locator(".selection-ask")).toBeVisible();
  });

  test("a click on the card's text still opens it", async ({ page }) => {
    await page.goto(url("/pipelines"), { waitUntil: "load" });
    await hydrated(page);
    await page
      .locator("article.catalog-card .catalog-card__why dd")
      .first()
      .click();
    await expect(page).toHaveURL(/\/pipelines\/devops\/startup$/);
  });

  test("Ctrl+click on a card opens it in a new tab", async ({
    page,
    context,
  }) => {
    await page.goto(url("/pipelines"), { waitUntil: "load" });
    await hydrated(page);
    const popup = context.waitForEvent("page");
    await page
      .locator("article.catalog-card .catalog-card__body dd")
      .nth(1)
      .click({ modifiers: ["ControlOrMeta"] });
    expect((await popup).url()).toMatch(/\/pipelines\/devops\/startup$/);
    await expect(page).toHaveURL(/\/pipelines$/);
  });

  test("project cards: text selectable, and a click opens the project", async ({
    page,
  }) => {
    await page.goto(url("/projects"), { waitUntil: "load" });
    await hydrated(page);
    const card = page.locator("article.project-card").first();
    const summary = card.locator("h3 + p");
    const href = await card.locator("a.card__link").getAttribute("href");
    const box = await summary.boundingBox();
    if (!box || !href) throw new Error("no project card");
    await page.mouse.move(box.x + 2, box.y + 8);
    await page.mouse.down();
    await page.mouse.move(box.x + box.width - 10, box.y + 8, { steps: 6 });
    await page.mouse.up();
    expect(
      await page.evaluate(() => document.getSelection()?.toString() ?? ""),
    ).not.toBe("");
    await expect(page).toHaveURL(/\/projects$/);

    await page.mouse.click(5, 5); // clears the selection
    await summary.click();
    await expect(page).toHaveURL(new RegExp(`${href}$`));
  });
});
