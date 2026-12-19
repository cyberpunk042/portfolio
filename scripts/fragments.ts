/**
 * Build output of the catalogue code fragments (app/routes/catalog-file.ts,
 * docs/catalog/file-delivery-design.md §6.7).
 *
 * React Router writes a `.data` file next to every prerendered path,
 * resource routes included. For a fragment that file is never requested: the
 * Files section fetches the fragment itself. Leaving them would publish a
 * second copy of every file's code (7.7 MB when this was written).
 */
import { readdir, rm } from "node:fs/promises";
import path from "node:path";
import { FRAGMENT_ROOT } from "../app/catalog/example-files.ts";

export async function dropFragmentData(clientDir: string): Promise<void> {
  const root = path.join(clientDir, FRAGMENT_ROOT);
  const entries = await readdir(root, { withFileTypes: true, recursive: true });
  const twins = entries
    .filter((e) => e.isFile() && e.name.endsWith(".data"))
    .map((e) => path.join(e.parentPath, e.name));
  await Promise.all(twins.map((file) => rm(file)));
  console.log(`Fragments: removed ${twins.length} unused .data files`);
}
