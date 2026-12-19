// The Files section loads a file's code when the reader opens it
// (docs/catalog/file-delivery-design.md §6.4–6.5, §6.8). Against the
// production build, like the rest of this suite.
import { expect, test, type Page } from "@playwright/test";
import { BASE_PATH } from "../../site.config.ts";

const ORIGIN = `http://127.0.0.1:${process.env.PLAYWRIGHT_PORT ?? 4173}`;
const url = (appPath: string) =>
  `${ORIGIN}${BASE_PATH.replace(/\/$/, "")}${appPath}`;

const PAGE = "/infrastructure/devops/startup";
const FILE = "file-infra-bootstrap-main-tf";
const GITHUB =
  "https://github.com/cyberpunk042/portfolio/blob/main/catalog/infrastructure/devops/startup/infra/bootstrap/main.tf";

/** Requests for code fragments made by the page. */
function countFragmentRequests(page: Page): () => number {
  let requests = 0;
  page.on("request", (request) => {
    if (request.url().includes("/catalog-files/")) requests += 1;
  });
  return () => requests;
}

const code = (page: Page, id: string) =>
  page.locator(`details#${id} pre.code code`);

// The summary's centre is where the explain buttons live (they sit left of
// the filetype · lines meta), so clicking there would open the assistant
// instead of toggling the file. The path is the file's own affordance.
const path = (page: Page, id: string) =>
  page.locator(`details#${id} summary code`);

test.describe("files load when opened", () => {
  test("the page itself carries no file code", async ({ page }) => {
    const fragments = countFragmentRequests(page);
    await page.goto(url(PAGE), { waitUntil: "load" });
    await expect(page.locator("details.file").first()).toBeAttached();
    expect(await page.locator("details.file pre.code").count()).toBe(0);
    expect(fragments()).toBe(0);
  });

  test("opening a file shows its code, fetched once", async ({ page }) => {
    const errors: string[] = [];
    page.on("console", (msg) => {
      if (msg.type() === "error") errors.push(msg.text());
    });
    const fragments = countFragmentRequests(page);
    await page.goto(url(PAGE), { waitUntil: "load" });
    await page.goto(url(PAGE), { waitUntil: "load" });

    await path(page, FILE).click();
    await expect(code(page, FILE)).toContainText("google_storage_bucket");
    expect(fragments()).toBe(1);

    // Closed and opened again: the code is kept, not fetched again.
    await path(page, FILE).click();
    await path(page, FILE).click();
    await expect(code(page, FILE)).toBeVisible();
    expect(fragments()).toBe(1);
    // Highlighted, not plain text; and nothing blocked by the CSP.
    expect(await code(page, FILE).locator("span.pl-k").count()).toBeGreaterThan(
      0,
    );
    expect(errors).toEqual([]);
  });

  // The Pages artifact leaves out every path segment starting with a dot
  // (scripts/preview.ts emulates that). Files like these must still load.
  for (const [id, text] of [
    ["file-dot-github-workflows-terraform-yml", "jobs:"],
    ["file-infra-dot-gitignore", ".terraform"],
  ] as const) {
    test(`a file whose path has a dot segment loads (${id})`, async ({
      page,
    }) => {
      await page.goto(url(PAGE), { waitUntil: "load" });
      await path(page, id).click();
      await expect(code(page, id)).toContainText(text);
    });
  }

  test("a link to a file opens it with its code", async ({ page }) => {
    await page.goto(url(`${PAGE}#${FILE}`), { waitUntil: "load" });
    await expect(page.locator(`details#${FILE}`)).toHaveAttribute("open", "");
    await expect(code(page, FILE)).toContainText("google_storage_bucket");
  });

  test("a README link to a file opens it with its code", async ({ page }) => {
    await page.goto(url(PAGE), { waitUntil: "load" });
    await page.locator(`.markdown a[href="#${FILE}"]`).first().click();
    await expect(page).toHaveURL(new RegExp(`#${FILE}$`));
    await expect(code(page, FILE)).toContainText("google_storage_bucket");
  });

  test("the explain buttons stay hidden until the card is hovered", async ({
    page,
  }) => {
    await page.goto(url(PAGE), { waitUntil: "load" });
    const card = page.locator(`details#${FILE}`);
    const explain = card.locator(".file__explain");
    // Hidden at rest: the buttons must not be hit-testable or visible.
    await expect(explain).toBeHidden();
    // Hovering the card reveals them.
    await card.locator("summary code").hover();
    await expect(explain).toBeVisible();
    // And they open the assistant, not the file.
    const [popup] = await Promise.all([
      page.waitForEvent("popup"),
      explain.getByRole("link", { name: /Explain on Claude/ }).click(),
    ]);
    expect(popup.url()).toContain("claude.ai");
    // The file itself is still closed: the click did not toggle it.
    await expect(card).not.toHaveAttribute("open", "");
  });

  // A path like gitops-repo/apps/web/overlays/production/kustomization.yaml
  // cannot share the summary row with the meta group. Such cards are
  // flagged at build time (data-long-path) and stack the meta onto its
  // own right-aligned line instead of wrapping mid-token (app.css).
  test("a long-path card stacks its meta below an unbroken path", async ({
    page,
  }) => {
    await page.setViewportSize({ width: 1280, height: 900 });
    await page.goto(url("/pipelines/devops/enterprise"), { waitUntil: "load" });
    const card = page.locator(
      "#file-gitops-repo-apps-web-overlays-production-kustomization-yaml",
    );
    await expect(card).toHaveAttribute("data-long-path", "");
    const geometry = await card.evaluate((el) => {
      const summary = el.querySelector("summary");
      const code = summary?.querySelector<HTMLElement>("code");
      const meta = el.querySelector<HTMLElement>(".file__meta");
      if (!summary || !code || !meta) throw new Error("card layout missing");
      const row = summary.getBoundingClientRect();
      const path = code.getBoundingClientRect();
      const metaBox = meta.getBoundingClientRect();
      return {
        // The path stays on one line, never wrapping mid-token.
        pathLines: Math.round(
          path.height / parseFloat(getComputedStyle(code).lineHeight || "16"),
        ),
        // The meta sits on the line below the path, right-aligned.
        metaBelow: metaBox.top >= path.bottom - 1,
        metaRight: Math.abs(metaBox.right - row.right) < 24,
        // And the row is exactly two lines tall, not a broken wrap.
        rowHeight: Math.round(row.height),
      };
    });
    expect(geometry.pathLines).toBe(1);
    expect(geometry.metaBelow).toBe(true);
    expect(geometry.metaRight).toBe(true);
    expect(geometry.rowHeight).toBeLessThan(100);
  });

  test("when the code cannot be loaded, the file is one link away on GitHub", async ({
    page,
  }) => {
    await page.route("**/catalog-files/**", (route) => route.abort());
    await page.goto(url(PAGE), { waitUntil: "load" });
    await path(page, FILE).click();
    const status = page.locator(`details#${FILE} .file__status`);
    await expect(status).toContainText("This file could not be loaded.");
    await expect(status.getByRole("link")).toHaveAttribute("href", GITHUB);
  });
});

test.describe("without JavaScript", () => {
  test.use({ javaScriptEnabled: false });

  test("an opened file links to its GitHub page", async ({ page }) => {
    await page.goto(url(PAGE), { waitUntil: "load" });
    await path(page, FILE).click();
    const link = page.locator(`details#${FILE} .file__status a`);
    await expect(link).toHaveText("Open this file on GitHub");
    await expect(link).toHaveAttribute("href", GITHUB);
  });
});
