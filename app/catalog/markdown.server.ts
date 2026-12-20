/**
 * README → HTML at build time.
 *
 * Safety: raw HTML in Markdown is disabled (`html: false`), so README content
 * can never inject markup or scripts; markdown-it's link validator rejects
 * javascript:/vbscript:/data: URLs. The result is set with
 * dangerouslySetInnerHTML only because it is produced here, from repository
 * files, by this renderer.
 */
import { existsSync, statSync } from "node:fs";
import path from "node:path";
import MarkdownIt from "markdown-it";
import { BASE_PATH } from "../../site.config";
import { IDENTITY } from "../content/identity";
import { LOCALES, type Locale } from "../content/types";
import { infrastructurePath, pipelinePath, tutorialPath } from "../routes.manifest";
import { fileAnchor, groupAnchor, groupFiles } from "./files";
import { highlight } from "./highlight.server";
import { exampleFileOf, sameExample, targetFragment } from "./links";

export interface RenderedReadme {
  /** One rendering per locale: links into the site carry the locale. */
  html: Record<Locale, string>;
  headings: { id: string; text: string }[];
}

/** Where the README lives and where its links may point. */
export interface ReadmeContext {
  /** Repository path of the README's directory, e.g. "catalog/pipelines/devops/startup". */
  dir: string;
  /** GitHub URL that repository paths are appended to, e.g. "https://github.com/o/r/blob/main". */
  blobRoot: string;
  /** URL prefix of every site page: the base path without its trailing slash ("/portfolio"). */
  base: string;
  /** Repository root on disk, to check that link targets exist. */
  root: string;
  /** Files the page shows in its Files section, in display order. */
  files: readonly string[];
  /**
   * Which document of the example is rendered: the README, shown on the
   * example's page, or the stack's TUTORIAL.md, shown on its own page
   * (`tutorialPath`). Decides where a link to the example's own files goes.
   */
  document: "README.md" | "TUTORIAL.md";
}

/**
 * Heading id as GitHub computes it (github-slugger): lower case, punctuation
 * and symbols removed, each space a hyphen. READMEs link to sections with
 * GitHub's anchors, so the same anchor must work on the site (UX-15).
 */
function slugify(text: string): string {
  return text
    .toLowerCase()
    .replace(/[^\p{L}\p{M}\p{N}\p{Pc} -]/gu, "")
    .replace(/ /g, "-");
}

/** Context of a catalogue README (or tutorial) in this repository and on this site. */
export function readmeContext(
  dir: string,
  files: readonly { path: string }[],
  document: ReadmeContext["document"] = "README.md",
): ReadmeContext {
  return {
    document,
    dir,
    blobRoot: `${IDENTITY.repo}/blob/main`,
    base: BASE_PATH.replace(/\/$/, ""),
    root: process.cwd(),
    files: groupFiles(files).flatMap((g) => g.files.map((f) => f.path)),
  };
}

/**
 * Href of a relative README link (UX-15): a page or file anchor on the site
 * when the site renders the target, its GitHub URL otherwise. Fails the build
 * on a link to a file that does not exist, which GitHub would show as a 404.
 */
function resolveRelative(href: string, ctx: ReadmeContext, locale: Locale): string {
  const source = `${ctx.dir}/${ctx.document}`;
  const hashAt = href.indexOf("#");
  const target = hashAt === -1 ? href : href.slice(0, hashAt);
  const fragment = hashAt === -1 ? "" : href.slice(hashAt);
  const repoPath = path.posix.normalize(path.posix.join(ctx.dir, decodeURI(target)));
  if (repoPath.startsWith("../")) throw new Error(`catalog: ${source} links outside the repository: ${href}`);
  if (!existsSync(path.join(ctx.root, repoPath))) {
    throw new Error(`catalog: ${source} links to a missing file: ${href}`);
  }
  const github = `${ctx.blobRoot}/${encodeURI(repoPath)}${fragment}`;
  const file = exampleFileOf(repoPath);
  if (!file) return github;
  const isDir = statSync(path.join(ctx.root, repoPath)).isDirectory();
  const examplePage =
    file.collection === "pipelines"
      ? pipelinePath(locale, file.discipline, file.tier)
      : infrastructurePath(locale, file.discipline, file.tier);

  // A stack's tutorial has its own page, in either direction.
  if (file.file === "TUTORIAL.md" && file.collection === "infrastructure") {
    if (sameExample(file, ctx.dir) && ctx.document === "TUTORIAL.md") return fragment || "#tutorial";
    return `${ctx.base}${tutorialPath(locale, file.discipline, file.tier)}${fragment}`;
  }

  if (sameExample(file, ctx.dir)) {
    // On the example's page an anchor is enough; the tutorial's page is
    // another page, so its links to the example's README and files carry it.
    const page = ctx.document === "README.md" ? "" : `${ctx.base}${examplePage}`;
    if (file.file === "README.md") return page ? `${page}${fragment}` : fragment || "#readme";
    if (isDir) {
      // A top-level folder has its own heading in the Files section; a deeper
      // one starts at its first file there.
      if (!file.file.includes("/") && ctx.files.some((f) => f.startsWith(`${file.file}/`))) return `${page}#${groupAnchor(file.file)}`;
      const first = ctx.files.find((f) => f.startsWith(`${file.file}/`));
      return first ? `${page}#${fileAnchor(first)}` : github;
    }
    return ctx.files.includes(file.file) ? `${page}#${fileAnchor(file.file)}` : github; // e.g. catalog.yaml, not shown
  }
  if (isDir) {
    throw new Error(`catalog: ${source} links to a folder of another example; link its README or a file: ${href}`);
  }
  return `${ctx.base}${examplePage}${targetFragment(file, fragment)}`;
}

/**
 * @param source README Markdown
 * @param ctx    the README's location, used to resolve its relative links
 */
export async function renderReadme(source: string, ctx: ReadmeContext): Promise<RenderedReadme> {
  const md = new MarkdownIt({ html: false, linkify: false, typographer: false });
  const env: { headings: { id: string; text: string }[] } = { headings: [] };

  // Collect fences first: highlighting is async, markdown-it rendering is not.
  const fences = md.parse(source, {}).filter((t) => t.type === "fence");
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
      for (let n = 1; used.has(id); n++) id = `${slugify(inline.content)}-${n}`;
      used.add(id);
      open.attrSet("id", id);
      if (open.tag === "h2") env.headings.push({ id, text: inline.content });
    }
  });

  // Relative links → the site or GitHub (resolveRelative); external links
  // don't leak the referrer. The README's own href is kept in token.meta, so
  // each locale's rendering resolves it afresh.
  const defaultLinkOpen = md.renderer.rules.link_open;
  md.renderer.rules.link_open = (tokens, idx, options, renderEnv, self) => {
    const token = tokens[idx];
    if (!token) return "";
    const locale = (renderEnv as { locale?: Locale } | undefined)?.locale;
    if (!locale) throw new Error("renderReadme: rendered without a locale");
    const meta = (token.meta ??= { href: token.attrGet("href") }) as { href: string | null };
    const original = meta.href;
    if (original != null) {
      const href = /^(https?:|mailto:|#)/.test(original) ? original : resolveRelative(original, ctx, locale);
      token.attrSet("href", href);
      if (/^https?:/.test(href)) token.attrSet("rel", "noreferrer");
    }
    return defaultLinkOpen
      ? defaultLinkOpen(tokens, idx, options, renderEnv, self)
      : self.renderToken(tokens, idx, options);
  };

  // Tables can be wider than the text column.
  md.renderer.rules.table_open = () => '<div class="table-wrap" tabindex="0"><table>\n';
  md.renderer.rules.table_close = () => "</table></div>\n";

  // Parse once (headings and ids are computed here), render once per locale.
  const tokens = md.parse(source, env);
  const html = Object.fromEntries(
    LOCALES.map((locale) => [locale, md.renderer.render(tokens, md.options, { locale })]),
  ) as Record<Locale, string>;
  return { html, headings: env.headings };
}
