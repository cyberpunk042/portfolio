/**
 * README → HTML at build time.
 *
 * Safety: raw HTML in Markdown is disabled (`html: false`), so README content
 * can never inject markup or scripts; markdown-it's link validator rejects
 * javascript:/vbscript:/data: URLs. The result is set with
 * dangerouslySetInnerHTML only because it is produced here, from repository
 * files, by this renderer.
 */
import MarkdownIt from "markdown-it";
import { highlight } from "./highlight.server";

export interface RenderedReadme {
  html: string;
  headings: { id: string; text: string }[];
}

function slugify(text: string): string {
  return text
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/[^a-z0-9\s-]/g, "")
    .trim()
    .replace(/\s+/g, "-");
}

/**
 * @param source   README Markdown
 * @param blobBase GitHub URL of the README's directory, used to turn relative
 *                 links ("./.github/workflows/ci.yml") into absolute ones.
 */
export async function renderReadme(source: string, blobBase: string): Promise<RenderedReadme> {
  const md = new MarkdownIt({ html: false, linkify: false, typographer: false });
  const env: { headings: { id: string; text: string }[] } = { headings: [] };

  // Collect fences first: highlighting is async, markdown-it rendering is not.
  const fences = md.parse(source, env).filter((t) => t.type === "fence");
  const highlighted = new Map<string, string>();
  for (const f of fences) {
    const lang = f.info.trim().split(/\s+/)[0] ?? "";
    highlighted.set(`${lang}\u0000${f.content}`, await highlight(f.content, lang));
  }

  md.renderer.rules.fence = (tokens, idx) => {
    const token = tokens[idx];
    if (!token) return "";
    const lang = token.info.trim().split(/\s+/)[0] ?? "";
    if (lang === "mermaid") {
      // GitHub renders Mermaid; the site draws its own graph from the YAML,
      // so the diagram source is kept available but collapsed.
      return `<details class="diagram-source"><summary>Diagram source (Mermaid)</summary><pre class="code" tabindex="0"><code>${md.utils.escapeHtml(token.content)}</code></pre></details>\n`;
    }
    const body = highlighted.get(`${lang}\u0000${token.content}`) ?? md.utils.escapeHtml(token.content);
    const label = lang ? ` data-lang="${md.utils.escapeHtml(lang)}"` : "";
    // Focusable so keyboard users can scroll long lines (WCAG 2.1.1; UX-10).
    return `<pre class="code" tabindex="0"${label}><code>${body}</code></pre>\n`;
  };

  // The page already renders the title: drop the README's first H1.
  // Give H2/H3 stable ids for the in-page table of contents.
  let firstH1 = true;
  const used = new Set<string>();
  md.core.ruler.push("headings", (state) => {
    const tokens = state.tokens;
    for (let i = 0; i < tokens.length; i++) {
      const open = tokens[i];
      const inline = tokens[i + 1];
      if (open?.type !== "heading_open" || !inline) continue;
      if (open.tag === "h1" && firstH1) {
        firstH1 = false;
        const close = tokens[i + 2];
        open.hidden = true;
        inline.children = [];
        inline.content = "";
        if (close) close.hidden = true;
        continue;
      }
      if (open.tag !== "h2" && open.tag !== "h3") continue;
      let id = slugify(inline.content) || "section";
      for (let n = 2; used.has(id); n++) id = `${slugify(inline.content)}-${n}`;
      used.add(id);
      open.attrSet("id", id);
      if (open.tag === "h2") env.headings.push({ id, text: inline.content });
    }
  });

  // Relative links → GitHub; external links don't leak the referrer.
  const defaultLinkOpen = md.renderer.rules.link_open;
  md.renderer.rules.link_open = (tokens, idx, options, renderEnv, self) => {
    const token = tokens[idx];
    const raw = token?.attrGet("href");
    const href = raw == null ? null : String(raw);
    if (token && href && !/^(https?:|mailto:|#)/.test(href)) {
      token.attrSet("href", new URL(href.replace(/^\.\//, ""), `${blobBase}/`).toString());
    }
    if (token && /^https?:/.test(String(token.attrGet("href") ?? ""))) token.attrSet("rel", "noreferrer");
    return defaultLinkOpen
      ? defaultLinkOpen(tokens, idx, options, renderEnv, self)
      : self.renderToken(tokens, idx, options);
  };

  // Tables can be wider than the text column.
  md.renderer.rules.table_open = () => '<div class="table-wrap" tabindex="0"><table>\n';
  md.renderer.rules.table_close = () => "</table></div>\n";

  const html = md.render(source, env);
  return { html, headings: env.headings };
}
