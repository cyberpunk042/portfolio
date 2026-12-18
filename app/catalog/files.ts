/** A folder of an example (first path segment), or null for root files. */
export interface FileGroup<T> {
  folder: string | null;
  files: T[];
}

/**
 * Groups files by top-level folder for display (UX-4): `.github` first
 * (it holds the workflows), other folders alphabetically, root files last.
 * Input order is kept inside each group.
 */
export function groupFiles<T extends { path: string }>(
  files: readonly T[],
): FileGroup<T>[] {
  const groups = new Map<string | null, T[]>();
  for (const file of files) {
    const slash = file.path.indexOf("/");
    const folder = slash === -1 ? null : file.path.slice(0, slash);
    const list = groups.get(folder) ?? [];
    list.push(file);
    groups.set(folder, list);
  }
  const rank = (folder: string | null) =>
    folder === ".github" ? 0 : folder === null ? 2 : 1;
  return [...groups.entries()]
    .map(([folder, list]) => ({ folder, files: list }))
    .sort(
      (a, b) =>
        rank(a.folder) - rank(b.folder) ||
        (a.folder ?? "").localeCompare(b.folder ?? ""),
    );
}

/**
 * Stable anchor for a file or folder heading. A leading dot is spelled out
 * ("dot-"), not dropped: `.github/` (workflows) and `github/` (a Terraform
 * root) sit side by side in some stacks and must not share an anchor.
 */
export function fileAnchor(path: string): string {
  return `file-${path
    .split("/")
    .map((segment) => segment.replace(/^\./, "dot-"))
    .join("/")
    .replace(/[^a-z0-9]+/gi, "-")
    .replace(/^-|-$/g, "")
    .toLowerCase()}`;
}

/** Stable anchor of a top-level folder's heading in the Files section. */
export function groupAnchor(folder: string | null): string {
  return `files-${fileAnchor(folder ?? "root").slice("file-".length)}`;
}
