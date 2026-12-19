// Selecting text in the page content shows a small toolbar that opens
// Claude or ChatGPT with the passage and the page's address pre-filled
// (app/components/SelectionAsk.tsx, askAi.ts). Against the production
// build, like the rest of this suite.
import { expect, test, type Page } from "@playwright/test";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const url = (appPath: string) =>
  `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${appPath}`;

const PAGE = "/pipelines/devops/startup";
const toolbar = (page: Page) => page.locator(".selection-ask");
/** A paragraph of README text (the README is in English on both versions). */
const PARAGRAPH = '[id="6-one-time-setup"] ~ p';

/** Waits until React has hydrated the page (the toolbar listens after that). */
async function open(page: Page, appPath: string) {
  await page.goto(url(appPath), { waitUntil: "load" });
  await page.waitForFunction(() =>
    Object.keys(document.querySelector("a.locale-switch") ?? {}).some((key) =>
      key.startsWith("__reactProps"),
    ),
  );
}

/** Drags the mouse across the start of the element, as a reader would. */
async function dragSelect(page: Page, selector: string) {
  const target = page.locator(selector).first();
  await target.scrollIntoViewIfNeeded();
  const box = await target.boundingBox();
  if (!box) throw new Error(`${selector} not drawn`);
  await page.mouse.move(box.x + 2, box.y + 6);
  await page.mouse.down();
  await page.mouse.move(box.x + Math.min(box.width - 4, 320), box.y + 6, {
    steps: 6,
  });
  return {
    release: () => page.mouse.up(),
  };
}

const selectedText = (page: Page) =>
  page.evaluate(() => document.getSelection()?.toString() ?? "");

/** The prompt a link pre-fills, decoded. */
async function promptOf(page: Page, name: RegExp) {
  const href = await toolbar(page)
    .getByRole("link", { name })
    .getAttribute("href");
  if (!href) throw new Error("no link");
  return { href, prompt: new URL(href).searchParams.get("q") ?? "" };
}

test.describe("Ask an assistant about selected text", () => {
  test("appears once the mouse is released, with both assistants", async ({
    page,
  }) => {
    await open(page, PAGE);
    const drag = await dragSelect(page, PARAGRAPH);
    await page.waitForTimeout(300);
    await expect(toolbar(page)).toHaveCount(0); // not while still selecting
    await drag.release();
    await expect(toolbar(page)).toBeVisible();

    const text = (await selectedText(page)).replace(/\s+/g, " ").trim();
    expect(text.length).toBeGreaterThan(3);

    const claude = await promptOf(page, /^Ask Claude/);
    expect(claude.href.startsWith("https://claude.ai/new?q=")).toBe(true);
    const chatgpt = await promptOf(page, /^Ask ChatGPT/);
    expect(chatgpt.href.startsWith("https://chatgpt.com/?q=")).toBe(true);

    for (const { prompt } of [claude, chatgpt]) {
      // The page's address, at the section the passage is in, then the
      // passage, then a question.
      expect(prompt).toMatch(
        new RegExp(
          `^From ${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${PAGE}#[\\w-]+:\\n\\n> `,
        ),
      );
      expect(prompt).toContain(`> ${text}\n\nExplain this passage.`);
    }

    for (const link of await toolbar(page).getByRole("link").all()) {
      await expect(link).toHaveAttribute("target", "_blank");
      await expect(link).toHaveAttribute("rel", "noopener noreferrer");
      await expect(link).toHaveAccessibleName(/opens in a new tab/);
    }
  });

  test("points at the heading the passage is under", async ({ page }) => {
    await open(page, PAGE);
    const drag = await dragSelect(page, PARAGRAPH);
    await drag.release();
    // The nearest heading with an id before that paragraph, read from the page.
    const expected = await page.evaluate((selector) => {
      let node = document.querySelector(selector)?.previousElementSibling;
      while (node && !/^H[1-6]$/.test(node.tagName))
        node = node.previousElementSibling;
      return node?.id ?? "";
    }, PARAGRAPH);
    expect(expected).not.toBe("");
    const { prompt } = await promptOf(page, /^Ask Claude/);
    expect(prompt.split("\n")[0]).toMatch(new RegExp(`#${expected}:$`));
  });

  test("clicking a link opens the assistant and keeps the selection", async ({
    page,
    context,
  }) => {
    // Nothing leaves the test machine: the assistant's page is not loaded.
    await context.route(/^https:\/\/(claude\.ai|chatgpt\.com)\//, (route) =>
      route.fulfill({ status: 200, contentType: "text/plain", body: "stub" }),
    );
    await open(page, PAGE);
    const drag = await dragSelect(page, PARAGRAPH);
    await drag.release();
    const before = await selectedText(page);
    const { href } = await promptOf(page, /^Ask ChatGPT/);

    const popup = page.waitForEvent("popup");
    await toolbar(page)
      .getByRole("link", { name: /^Ask ChatGPT/ })
      .click();
    expect((await popup).url()).toBe(href);
    expect(await selectedText(page)).toBe(before);
  });

  test("Escape hides it; a click elsewhere removes it with the selection", async ({
    page,
  }) => {
    await open(page, PAGE);
    let drag = await dragSelect(page, PARAGRAPH);
    await drag.release();
    await expect(toolbar(page)).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(toolbar(page)).toHaveCount(0);
    expect(await selectedText(page)).not.toBe("");

    drag = await dragSelect(page, PARAGRAPH);
    await drag.release();
    await expect(toolbar(page)).toBeVisible();
    await page.mouse.click(5, 500);
    await expect(toolbar(page)).toHaveCount(0);
  });

  // Chromium extends a selection from the keyboard only with caret
  // browsing (F7); that, and assistive technology, change the selection
  // without any mouse press, as here.
  test("a selection made without the mouse shows it too", async ({ page }) => {
    await open(page, PAGE);
    await page.evaluate((selector) => {
      const paragraph = document.querySelector(selector);
      if (!paragraph) throw new Error("no paragraph");
      const text = document
        .createTreeWalker(paragraph, NodeFilter.SHOW_TEXT)
        .nextNode();
      if (!text?.textContent) throw new Error("no text");
      document
        .getSelection()
        ?.setBaseAndExtent(
          text,
          0,
          text,
          Math.min(20, text.textContent.length),
        );
    }, PARAGRAPH);
    await expect(toolbar(page)).toBeVisible();
  });

  test("not for text outside the page content", async ({ page }) => {
    await open(page, PAGE);
    const drag = await dragSelect(page, ".site-footer p.muted");
    await drag.release();
    await page.waitForTimeout(400);
    expect(await selectedText(page)).not.toBe("");
    await expect(toolbar(page)).toHaveCount(0);
  });

  test("in French, the prompt and labels are French", async ({ page }) => {
    await open(page, `/fr${PAGE}`);
    const drag = await dragSelect(page, PARAGRAPH);
    await drag.release();
    const { prompt } = await promptOf(page, /^Demander à Claude/);
    expect(prompt).toMatch(/^Extrait de .*\/fr\/pipelines\/devops\/startup/);
    expect(prompt.endsWith("Explique-moi ce passage.")).toBe(true);
  });

  test("raises no console error or CSP violation", async ({ page }) => {
    const errors: string[] = [];
    page.on("console", (message) => {
      if (message.type() === "error") errors.push(message.text());
    });
    await open(page, PAGE);
    const drag = await dragSelect(page, PARAGRAPH);
    await drag.release();
    await expect(toolbar(page)).toBeVisible();
    expect(errors).toEqual([]);
  });
});
