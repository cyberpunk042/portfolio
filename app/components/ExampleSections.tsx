import { fileAnchor, groupFiles } from "../catalog/files";
import { count, type UiStrings } from "../i18n/ui";
import type { TocItem } from "./PageToc";

type CatalogUi = UiStrings["catalog"];

interface File {
  path: string;
  language: string | undefined;
  lines: number;
  html: string;
}

function groupAnchor(folder: string | null): string {
  return `files-${fileAnchor(folder ?? "root").slice("file-".length)}`;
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
        className="markdown prose"
        lang="en"
        dangerouslySetInnerHTML={{ __html: html }}
      />
    </section>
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
