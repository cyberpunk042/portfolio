/**
 * One catalogue file's highlighted code, as an HTML fragment
 * (docs/catalog/file-delivery-design.md §6.1). A resource route: no
 * component, so the prerender writes the loader's response as a static file,
 * fetched by the Files section when the reader opens that file.
 *
 *   /catalog-files/<collection>/<discipline>/<tier>/<file path>.html
 *
 * The fragment is the highlighter's output only: no document, no script. It
 * is inserted into a page whose own Content-Security-Policy applies.
 */
import { getCatalog } from "../catalog/catalog.server";
import { hasStack, isDiscipline, isTier } from "../catalog/ids";
import { getInfrastructure } from "../catalog/infrastructure.server";
import type { Route } from "./+types/catalog-file";

function notFound(): Response {
  return new Response(null, { status: 404, statusText: "Not Found" });
}

export async function loader({ params }: Route.LoaderArgs) {
  const [collection, discipline, tier, ...rest] = params["*"].split("/");
  const file = rest.join("/").replace(/\.html$/, "");
  if (!isDiscipline(discipline) || !isTier(tier) || file === "")
    return notFound();

  let files: readonly { path: string; html: string }[] | undefined;
  if (collection === "pipelines")
    files = (await getCatalog()).pipelines[discipline][tier].files;
  else if (collection === "infrastructure" && hasStack(discipline, tier))
    files = (await getInfrastructure()).stacks[discipline]?.[tier]?.files;

  const match = files?.find((f) => f.path === file);
  if (!match) return notFound();
  return new Response(match.html, {
    headers: { "Content-Type": "text/html; charset=utf-8" },
  });
}
