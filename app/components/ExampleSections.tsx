import { useEffect, useRef } from "react";
import { useHref, useLocation, useNavigate } from "react-router";
import { fileAnchor, groupAnchor, groupFiles } from "../catalog/files";
import { count, type UiStrings } from "../i18n/ui";
import type { TocItem } from "./PageToc";

type CatalogUi = UiStrings["catalog"];

interface File {
  path: string;
  language: string | undefined;
  lines: number;
  html: string;
}

/** "Explanation" and "Files" entries of the on-this-page list. */
export function exampleTocItems(
  ui: CatalogUi,
  readme: { headings: { id: string; text: string }[] },
  files: readonly File[],
): TocItem[] {
  return [
    {
      id: "readme",
      label: ui.readme,
      children: readme.headings.map((h) => ({ id: h.id, label: h.text })),
    },
    {
      id: "files",
      label: `${ui.files} (${String(files.length)})`,
      children: groupFiles(files).map((group) => ({
        id: groupAnchor(group.folder),
        label: group.folder ? `${group.folder}/` : ui.rootFiles,
      })),
    },
  ];
}

/**
 * README links into the site (UX-15) are plain <a> elements in build-time
 * HTML. Following them with the router, like every other link of the site,
 * keeps the app loaded instead of reloading the page. Modified clicks (new
 * tab, download) and links elsewhere keep the browser's behaviour.
 */
function useRouterLinks(ref: React.RefObject<HTMLElement | null>) {
  const navigate = useNavigate();
  const root = useHref("/"); // the basename, e.g. "/portfolio/"
  useEffect(() => {
    const element = ref.current;
    if (!element) return;
    const onClick = (event: MouseEvent) => {
      if (event.defaultPrevented || event.button !== 0) return;
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey)
        return;
      const link = (event.target as Element | null)?.closest("a");
      if (!link || link.target || link.hasAttribute("download")) return;
      const url = new URL(link.href);
      if (url.origin !== window.location.origin) return;
      if (!`${url.pathname}/`.startsWith(root)) return;
      if (url.pathname === window.location.pathname) return; // same page: the browser scrolls
      event.preventDefault();
      void navigate(
        `${url.pathname.slice(root.length - 1)}${url.search}${url.hash}`,
      );
    };
    element.addEventListener("click", onClick);
    return () => {
      element.removeEventListener("click", onClick);
    };
  }, [ref, navigate, root]);
}

/** The example's README, rendered at build time. */
export function ReadmeSection({
  ui,
  locale,
  html,
}: {
  ui: CatalogUi;
  locale: string;
  html: string;
}) {
  const body = useRef<HTMLDivElement>(null);
  useRouterLinks(body);
  return (
    <section id="readme" className="section" aria-labelledby="readme-title">
      <h2 id="readme-title">{ui.readme}</h2>
      {ui.readmeLanguageNote ? (
        <p className="callout callout--info" lang={locale}>
          {ui.readmeLanguageNote}
        </p>
      ) : null}
      {/* Produced at build time from the repository README by
      app/catalog/markdown.server.ts with raw HTML disabled. */}
      <div
        ref={body}
        className="markdown prose"
        lang="en"
        dangerouslySetInnerHTML={{ __html: html }}
      />
    </section>
  );
}

/**
 * Opens a file's <details> when the URL targets it (UX-15): a README link to
 * a file lands on its entry, which is collapsed by default. Runs on load,
 * after router navigation and on in-page hash changes.
 */
function useOpenTargetedFile() {
  const { hash } = useLocation();
  useEffect(() => {
    const open = () => {
      const id = decodeURIComponent(window.location.hash.slice(1));
      const target = id ? document.getElementById(id) : null;
      if (target instanceof HTMLDetailsElement && !target.open) {
        target.open = true;
        target.scrollIntoView();
      }
    };
    open();
    window.addEventListener("hashchange", open);
    return () => {
      window.removeEventListener("hashchange", open);
    };
  }, [hash]);
}

/** Every file of the example, grouped by top-level folder (UX-4). */
export function FilesSection({
  ui,
  intro,
  files,
}: {
  ui: CatalogUi;
  intro: string;
  files: readonly File[];
}) {
  useOpenTargetedFile();
  return (
    <section id="files" className="section" aria-labelledby="files-title">
      <h2 id="files-title">{ui.files}</h2>
      <p className="muted">{intro}</p>
      {groupFiles(files).map((group) => (
        <div key={group.folder ?? ""} className="file-group">
          <h3 id={groupAnchor(group.folder)} className="file-group__title">
            <code>{group.folder ? `${group.folder}/` : ui.rootFiles}</code>
            <span className="muted">
              {count(group.files.length, ui.fileCount)}
            </span>
          </h3>
          {group.files.map((f) => (
            <details key={f.path} id={fileAnchor(f.path)} className="file">
              <summary>
                <code>{f.path}</code>
                <span className="muted">
                  {f.language ?? "text"} · {count(f.lines, ui.lines)}
                </span>
              </summary>
              <pre className="code" lang="en" tabIndex={0}>
                <code dangerouslySetInnerHTML={{ __html: f.html }} />
              </pre>
            </details>
          ))}
        </div>
      ))}
    </section>
  );
}
