/**
 * "Ask Claude / Ask ChatGPT" about a selected passage: builds the prompt and
 * the links. Nothing is sent by the site: each link opens the assistant in a
 * new tab with the prompt pre-filled, and the reader decides whether to send
 * it.
 *
 * Both assistants read the prompt from a `q` query parameter
 * (claude.ai/new?q=…, chatgpt.com/?q=…). Neither is documented by its
 * vendor; both are widely used and only pre-fill the input. If one stops
 * working, the link still opens a new chat.
 */
import type { Locale } from "../content/types";

export type Assistant = "claude" | "chatgpt";

export const ASSISTANT_URL: Record<Assistant, string> = {
  claude: "https://claude.ai/new",
  chatgpt: "https://chatgpt.com/",
};

/**
 * Longest passage quoted, in characters. Keeps the link well under the URL
 * lengths servers and browsers accept (about 8 KB is a safe floor; percent
 * encoding can triple non-ASCII text).
 */
export const MAX_QUOTE = 1500;

/** Shortest selection worth a prompt: a word, not a stray click. */
export const MIN_QUOTE = 3;

/** Whitespace collapsed, and cut at a word boundary past MAX_QUOTE. */
export function quoteOf(selected: string): string {
  const text = selected.replace(/\s+/g, " ").trim();
  if (text.length <= MAX_QUOTE) return text;
  const cut = text.slice(0, MAX_QUOTE);
  const space = cut.lastIndexOf(" ");
  return `${cut.slice(0, space > MAX_QUOTE * 0.8 ? space : MAX_QUOTE)}…`;
}

const FRAMING: Record<Locale, (url: string, quote: string) => string> = {
  en: (url, quote) => `From ${url}:\n\n> ${quote}\n\nExplain this passage.`,
  fr: (url, quote) =>
    `Extrait de ${url} :\n\n> ${quote}\n\nExplique-moi ce passage.`,
};

/** The prompt: where the passage comes from, the passage, and a question. */
export function promptFor(locale: Locale, url: string, selected: string) {
  return FRAMING[locale](url, quoteOf(selected));
}

/**
 * "Explain this file" about a catalogue file: the file's address on this
 * site and its name, with no passage quoted — the reader asks about the
 * file itself, and the assistant reads it from the link (or from the
 * reader's own context). Same `q` pre-fill as the selection prompt.
 */
export function filePromptFor(
  locale: Locale,
  url: string,
  fileName: string,
): string {
  return locale === "fr"
    ? `Peux-tu expliquer ce fichier de dépôt ?\n\n${url}\n\nFichier : ${fileName}`
    : `Can you explain this repository file?\n\n${url}\n\nFile: ${fileName}`;
}

/** The link that opens `assistant` with the prompt pre-filled. */
export function askUrl(assistant: Assistant, prompt: string): string {
  // Percent-encoded, not form-encoded: "%20", never "+", for a space.
  return `${ASSISTANT_URL[assistant]}?q=${encodeURIComponent(prompt)}`;
}
