import type { Block, Locale } from "../content/types";
import { PipelineDiagram } from "./PipelineDiagram";
import { Bars, Flow, Gallery, RewriteTable, Showcase } from "./Visuals";

const VISUAL = new Set<Block["type"]>([
  "showcase",
  "gallery",
  "rewrite",
  "bars",
  "flow",
]);

/** Renders the typed block model used by project write-ups. */
export function Blocks({
  blocks,
  locale,
}: {
  blocks: readonly Block[];
  locale: Locale;
}) {
  return (
    <div
      className={`prose${blocks.some((b) => VISUAL.has(b.type)) ? " prose--visual" : ""}`}
    >
      {blocks.map((block, i) => (
        <BlockView key={i} block={block} locale={locale} />
      ))}
    </div>
  );
}

function BlockView({ block, locale }: { block: Block; locale: Locale }) {
  switch (block.type) {
    case "heading":
      return <h2>{block.text}</h2>;
    case "paragraph":
      return <p>{block.text}</p>;
    case "list":
      return (
        <ul>
          {block.items.map((item) => (
            <li key={item}>{item}</li>
          ))}
        </ul>
      );
    case "definitions":
      return (
        <dl className="definitions">
          {block.items.map((item) => (
            <div key={item.label} className="definitions__item">
              <dt>{item.label}</dt>
              <dd>{item.text}</dd>
            </div>
          ))}
        </dl>
      );
    case "table":
      return (
        <div
          className="table-wrap"
          role="region"
          aria-label={block.caption ?? block.columns.join(", ")}
          tabIndex={0}
        >
          <table>
            {block.caption ? <caption>{block.caption}</caption> : null}
            <thead>
              <tr>
                {block.columns.map((c) => (
                  <th key={c} scope="col">
                    {c}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {block.rows.map((row) => (
                <tr key={row.join("|")}>
                  {row.map((cell, j) =>
                    j === 0 ? (
                      <th key={j} scope="row">
                        {cell}
                      </th>
                    ) : (
                      <td key={j}>{cell}</td>
                    ),
                  )}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      );
    case "pipeline-diagram":
      return <PipelineDiagram locale={locale} />;
    case "showcase":
      return <Showcase {...block} />;
    case "gallery":
      return <Gallery items={block.items} />;
    case "rewrite":
      return <RewriteTable {...block} />;
    case "bars":
      return <Bars {...block} />;
    case "flow":
      return <Flow {...block} />;
    case "callout":
      return (
        <aside className={`callout callout--${block.tone}`}>
          <p className="callout__title">{block.title}</p>
          <p>{block.text}</p>
        </aside>
      );
    default: {
      const exhaustive: never = block;
      return exhaustive;
    }
  }
}
