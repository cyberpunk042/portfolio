import { useEffect, useRef, useState, useSyncExternalStore } from "react";
import { useHref, useLocation, useNavigate } from "react-router";
import { useLocale } from "../i18n/use-locale";
import { SITE_ORIGIN } from "../../site.config";
import { fileAnchor, groupAnchor, groupFiles } from "../catalog/files";
import { count, type UiStrings } from "../i18n/ui";
import { askUrl, filePromptFor, type Assistant } from "./askAi";
import type { TocItem } from "./PageToc";

type CatalogUi = UiStrings["catalog"];

interface File {
  path: string;
  language: string | undefined;
  lines: number;
  /** App-relative URL of the file's highlighted code (catalog-file.ts). */
  fragment: string;
  /** The file on GitHub. */
  source: string;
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

type Code =
  | { state: "idle" }
  | { state: "loading" }
  | { state: "ready"; html: string }
  | { state: "failed" };

const noSubscription = () => () => {};

/**
 * True once the page has hydrated. During hydration React uses the server
 * snapshot (false), so the first client render matches the prerendered
 * HTML; it then re-renders with the client snapshot (true).
 */
function useHydrated(): boolean {
  return useSyncExternalStore(
    noSubscription,
    () => true,
    () => false,
  );
}

/**
 * "Explain on Claude / Explain on ChatGPT" for one file: opens the
 * assistant in a new tab with the file's address on this site and its name
 * pre-filled (askAi.ts). Like the selection toolbar, nothing is sent by the
 * site; the reader decides whether to send the prompt.
 *
 * The address is built from the origin and page passed by the caller (the
 * request's URL during rendering, window.location after hydration), so the
 * prerendered HTML carries the deployed address and never touches window
 * at render time.
 */
function FileExplainLinks({
  ui,
  file,
  origin,
  pageHref,
}: {
  ui: CatalogUi;
  file: File;
  origin: string;
  pageHref: string;
}) {
  const { locale } = useLocale();
  const strings = ui.fileExplain;
  const prompt = filePromptFor(
    locale,
    `${origin}${pageHref}#${fileAnchor(file.path)}`,
    file.path,
  );
  const link = (assistant: Assistant, label: string) => (
    <a
      href={askUrl(assistant, prompt)}
      target="_blank"
      rel="noopener noreferrer"
      className="file__explain-link"
      aria-label={`${label} (${strings.newTab})`}
      // The summary toggles the file; the press must not open it.
      onClick={(event) => {
        event.stopPropagation();
      }}
    >
      {label}
      <span aria-hidden="true"> ↗</span>
    </a>
  );
  return (
    <span
      className="file__explain"
      role="group"
      aria-label={strings.label}
      onClick={(event) => {
        event.stopPropagation();
      }}
    >
      {link("claude", strings.claude)}
      {link("chatgpt", strings.chatgpt)}
    </span>
  );
}

/**
 * One file: its summary always, its code once opened
 * (docs/catalog/file-delivery-design.md §6.4). The code is fetched on the
 * first open, whatever opened it (a click, a deep link, a README link), and
 * kept for later opens. Without JavaScript, or if the request fails, the
 * file's GitHub page is one link away.
 */
function FileEntry({
  ui,
  file,
  root,
  origin,
  pageHref,
  hydrated,
}: {
  ui: CatalogUi;
  file: File;
  root: string;
  origin: string;
  pageHref: string;
  hydrated: boolean;
}) {
  const [code, setCode] = useState<Code>({ state: "idle" });
  const request = useRef<AbortController | null>(null);
  useEffect(
    () => () => {
      request.current?.abort();
    },
    [],
  );

  const load = () => {
    if (code.state === "loading" || code.state === "ready") return;
    const controller = new AbortController();
    request.current = controller;
    setCode({ state: "loading" });
    fetch(`${root}${file.fragment.slice(1)}`, { signal: controller.signal })
      .then(async (response) => {
        if (!response.ok) throw new Error(`HTTP ${String(response.status)}`);
        setCode({ state: "ready", html: await response.text() });
      })
      .catch(() => {
        if (!controller.signal.aborted) setCode({ state: "failed" });
      });
  };

  const githubLink = (
    <a href={file.source} rel="noreferrer">
      {ui.fileOnGitHub}
    </a>
  );
  let body: React.ReactNode;
  if (code.state === "ready") {
    body = (
      <pre className="code" lang="en" tabIndex={0}>
        {/* The highlighter's build-time output for this file, from this
        site's origin (catalog-file.ts). */}
        <code dangerouslySetInnerHTML={{ __html: code.html }} />
      </pre>
    );
  } else if (code.state === "failed") {
    body = (
      <p className="file__status" role="status">
        {ui.fileLoadFailed} {githubLink}
      </p>
    );
  } else if (hydrated) {
    body = (
      <p className="file__status muted" role="status" aria-busy="true">
        {ui.fileLoading}
      </p>
    );
  } else {
    // Prerendered HTML, before or without JavaScript.
    body = <p className="file__status">{githubLink}</p>;
  }

  return (
    <details
      id={fileAnchor(file.path)}
      className="file"
      data-fragment={file.fragment}
      onToggle={(event) => {
        if (event.currentTarget.open) load();
      }}
    >
      <summary>
        <code>{file.path}</code>
        <span className="file__meta">
          <span className="muted">
            {file.language ?? "text"} · {count(file.lines, ui.lines)}
          </span>
          <FileExplainLinks
            ui={ui}
            file={file}
            origin={origin}
            pageHref={pageHref}
          />
        </span>
      </summary>
      {body}
    </details>
  );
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
  const root = useHref("/"); // the basename, e.g. "/portfolio/"
  const { pathname } = useLocation();
  const hydrated = useHydrated();
  // The deployed origin: the browser's after hydration, the build-time
  // coordinate (site.config) while prerendering — window is not available
  // at render time, and both agree on the live site.
  const origin =
    typeof window === "undefined" ? SITE_ORIGIN : window.location.origin;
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
            <FileEntry
              key={f.path}
              ui={ui}
              file={f}
              root={root}
              origin={origin}
              pageHref={pathname}
              hydrated={hydrated}
            />
          ))}
        </div>
      ))}
    </section>
  );
}
