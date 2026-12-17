import { describe, expect, it } from "vitest";
import { fileAnchor, groupFiles } from "../app/catalog/files";

describe("file groups", () => {
  it("puts .github first, folders alphabetically, root files last", () => {
    const groups = groupFiles(
      [
        ".github/workflows/ci.yml",
        "Dockerfile",
        "scripts/a.sh",
        ".github/CODEOWNERS",
        "data/schema.json",
        "uv.lock",
      ].map((path) => ({ path })),
    );
    expect(groups.map((g) => g.folder)).toEqual([
      ".github",
      "data",
      "scripts",
      null,
    ]);
    expect(groups[0]?.files.map((f) => f.path)).toEqual([
      ".github/workflows/ci.yml",
      ".github/CODEOWNERS",
    ]);
    expect(groups[3]?.files.map((f) => f.path)).toEqual([
      "Dockerfile",
      "uv.lock",
    ]);
  });

  it("builds stable, URL-safe anchors", () => {
    expect(fileAnchor(".github/workflows/ml-ci.yml")).toBe(
      "file-github-workflows-ml-ci-yml",
    );
  });
});
