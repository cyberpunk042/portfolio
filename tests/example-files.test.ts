// Code fragments of the Files section (docs/catalog/file-delivery-design.md):
// where each file's code is published, that the prerender list and the
// pages name exactly the same files, and what the resource route answers.
import { beforeAll, describe, expect, it } from "vitest";
import { getCatalog } from "../app/catalog/catalog.server";
import {
  examples,
  fragmentPath,
  fragmentPaths,
} from "../app/catalog/example-files";
import { getInfrastructure } from "../app/catalog/infrastructure.server";
import { pipelineView, stackView } from "../app/catalog/view.server";
import { loader } from "../app/routes/catalog-file";

// Same one-time catalogue load as tests/catalog.test.ts.
beforeAll(async () => {
  await Promise.all([getCatalog(), getInfrastructure()]);
}, 30_000);

/** Calls the resource route the way the prerender does. */
async function fragment(splat: string): Promise<Response> {
  return loader({ params: { "*": splat } } as Parameters<typeof loader>[0]);
}

describe("fragment paths", () => {
  it("are named after the file's anchor, the same in every locale", () => {
    expect(
      fragmentPath(
        "infrastructure",
        "mlops",
        "enterprise",
        "bootstrap/main.tf",
      ),
    ).toBe(
      "/catalog-files/infrastructure/mlops/enterprise/file-bootstrap-main-tf.html",
    );
    expect(
      fragmentPath(
        "pipelines",
        "devops",
        "startup",
        ".github/workflows/ci.yml",
      ),
    ).toBe(
      "/catalog-files/pipelines/devops/startup/file-dot-github-workflows-ci-yml.html",
    );
  });

  it("never have a segment starting with a dot, which Pages would not deploy", async () => {
    // actions/upload-pages-artifact archives with --exclude=.github and
    // --exclude=.[^/]*: such a fragment would be missing from the live site.
    const paths = await fragmentPaths();
    expect(paths.filter((p) => /\/\./.test(p))).toEqual([]);
    expect(paths.filter((p) => !/^[a-z0-9/-]+\.html$/.test(p))).toEqual([]);
  });

  it("cover every file the pages list, and nothing else", async () => {
    const listed: string[] = [];
    for (const { collection, discipline, tier } of examples()) {
      const view =
        collection === "pipelines"
          ? await pipelineView(discipline, tier, "en")
          : await stackView(discipline, tier, "en");
      listed.push(...view.files.map((f) => f.fragment));
    }
    const prerendered = await fragmentPaths();
    expect(new Set(prerendered).size).toBe(prerendered.length);
    expect([...listed].sort()).toEqual([...prerendered].sort());
  });
});

describe("page data", () => {
  it("describes each file without carrying its code", async () => {
    const view = await stackView("mlops", "enterprise", "fr");
    const main = view.files.find((f) => f.path === "bootstrap/main.tf");
    expect(main).toEqual({
      path: "bootstrap/main.tf",
      language: expect.any(String) as unknown,
      lines: expect.any(Number) as unknown,
      fragment:
        "/catalog-files/infrastructure/mlops/enterprise/file-bootstrap-main-tf.html",
      source:
        "https://github.com/cyberpunk042/portfolio/blob/main/catalog/infrastructure/mlops/enterprise/bootstrap/main.tf",
      longPath: false,
    });
    expect(JSON.stringify(view.files)).not.toContain("pl-");
  });
});

describe("catalog-files resource route", () => {
  it("answers a listed file with its highlighted code", async () => {
    const response = await fragment(
      "infrastructure/mlops/enterprise/file-bootstrap-main-tf.html",
    );
    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toBe(
      "text/html; charset=utf-8",
    );
    const infra = await getInfrastructure();
    const expected = infra.stacks.mlops?.enterprise?.files.find(
      (f) => f.path === "bootstrap/main.tf",
    )?.html;
    expect(await response.text()).toBe(expected);
  });

  it("answers a pipeline file too", async () => {
    const response = await fragment(
      "pipelines/devops/startup/file-dot-github-workflows-ci-cd-yml.html",
    );
    expect(response.status).toBe(200);
  });

  it.each([
    ["an unknown file", "infrastructure/mlops/enterprise/file-nope-tf.html"],
    [
      "an unknown collection",
      "elsewhere/mlops/enterprise/file-bootstrap-main-tf.html",
    ],
    ["an unknown discipline", "pipelines/finops/startup/file-dockerfile.html"],
    ["an unknown tier", "pipelines/devops/huge/file-dockerfile.html"],
    ["no file", "pipelines/devops/startup"],
    ["a name without .html", "pipelines/devops/startup/file-dockerfile"],
    [
      "the old path-based name",
      "infrastructure/mlops/enterprise/bootstrap/main.tf.html",
    ],
    [
      "a README, which is the page itself",
      "pipelines/devops/startup/file-readme-md.html",
    ],
  ])("answers 404 for %s", async (_, splat) => {
    expect((await fragment(splat)).status).toBe(404);
  });
});
