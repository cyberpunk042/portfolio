/**
 * The "Ask Claude / Ask ChatGPT" links over selected text (askAi.ts): the
 * prompt names the page and quotes the passage; the link pre-fills it.
 */
import { describe, expect, it } from "vitest";
import { askUrl, MAX_QUOTE, promptFor, quoteOf } from "../app/components/askAi";

const PAGE =
  "https://example.github.io/portfolio/pipelines/devops/startup#6-one-time-setup";

describe("quoteOf", () => {
  it("collapses whitespace from the page's layout", () => {
    expect(quoteOf("  No key\n\n  is   stored. ")).toBe("No key is stored.");
  });

  it("keeps a passage up to the limit whole", () => {
    const text = "a".repeat(MAX_QUOTE);
    expect(quoteOf(text)).toBe(text);
  });

  it("cuts a longer passage at a word, with an ellipsis", () => {
    const words = Array.from({ length: 400 }, (_, i) => `word${String(i)}`);
    const quote = quoteOf(words.join(" "));
    expect(quote.length).toBeLessThanOrEqual(MAX_QUOTE + 1);
    expect(quote.endsWith("…")).toBe(true);
    expect(quote.slice(0, -1)).toMatch(/word\d+$/);
    expect(words.join(" ").startsWith(quote.slice(0, -1))).toBe(true);
  });
});

describe("promptFor", () => {
  it("names the page, quotes the passage and asks, in English", () => {
    expect(promptFor("en", PAGE, "No key is stored.")).toBe(
      `From ${PAGE}:\n\n> No key is stored.\n\nExplain this passage.`,
    );
  });

  it("does the same in French", () => {
    expect(promptFor("fr", PAGE, "Aucune clé.")).toBe(
      `Extrait de ${PAGE} :\n\n> Aucune clé.\n\nExplique-moi ce passage.`,
    );
  });
});

describe("askUrl", () => {
  const prompt = promptFor("fr", PAGE, "Aucune clé & rien d'autre?");

  it("opens a new Claude chat with the prompt", () => {
    const url = new URL(askUrl("claude", prompt));
    expect(url.origin + url.pathname).toBe("https://claude.ai/new");
    expect(url.searchParams.get("q")).toBe(prompt);
  });

  it("opens a new ChatGPT chat with the prompt", () => {
    const url = new URL(askUrl("chatgpt", prompt));
    expect(url.origin + url.pathname).toBe("https://chatgpt.com/");
    expect(url.searchParams.get("q")).toBe(prompt);
  });

  it("percent-encodes: no '+' for spaces, '&' and '#' kept in the value", () => {
    const href = askUrl("claude", prompt);
    expect(href).not.toContain("+");
    expect(href).toContain("%20");
    expect(href.split("?")[1]?.split("&")).toHaveLength(1);
    expect(href).not.toContain("#");
  });

  it("stays well under 8 KB with the longest quote", () => {
    const longest = promptFor("fr", PAGE, "é ".repeat(5000));
    expect(askUrl("chatgpt", longest).length).toBeLessThan(8000);
  });
});
