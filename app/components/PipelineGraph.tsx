import type { JobNode, WorkflowGraph } from "../catalog/graph";
import { count, type UiStrings } from "../i18n/ui";

const NODE_W = 216;
const NODE_H = 58;
const COL_GAP = 64;
const ROW_GAP = 18;
const PAD = 12;
const MAX_LABEL = 27;

interface Placed extends JobNode {
  x: number;
  y: number;
}

function layout(graph: WorkflowGraph): {
  nodes: Placed[];
  width: number;
  height: number;
} {
  const columns: JobNode[][] = Array.from({ length: graph.levels }, () => []);
  for (const job of graph.jobs) columns[job.level]?.push(job);
  const tallest = Math.max(1, ...columns.map((c) => c.length));
  const height = PAD * 2 + tallest * NODE_H + (tallest - 1) * ROW_GAP;
  const nodes = columns.flatMap((column, level) => {
    const columnHeight = column.length * NODE_H + (column.length - 1) * ROW_GAP;
    const top = (height - columnHeight) / 2;
    return column.map((job, row) => ({
      ...job,
      x: PAD + level * (NODE_W + COL_GAP),
      y: top + row * (NODE_H + ROW_GAP),
    }));
  });
  const width =
    PAD * 2 + graph.levels * NODE_W + Math.max(0, graph.levels - 1) * COL_GAP;
  return { nodes, width, height };
}

function truncate(text: string): string {
  return text.length > MAX_LABEL ? `${text.slice(0, MAX_LABEL - 1)}…` : text;
}

function subtitle(job: JobNode, ui: UiStrings["catalog"]): string {
  if (job.kind === "reusable")
    return `${ui.calls} ${job.calls?.replace(/^\.\/\.github\/workflows\//, "") ?? ""}`;
  const parts = [count(job.steps, ui.steps)];
  if (job.matrix) parts.push(ui.matrix);
  if (job.environment) parts.push(`env: ${job.environment}`);
  return parts.join(" · ");
}

/**
 * Job graph of one workflow, laid out by dependency depth. Static SVG built
 * from build-time data; the list below it carries the same information for
 * screen readers and narrow screens.
 */
export function PipelineGraph({
  graph,
  ui,
}: {
  graph: WorkflowGraph;
  ui: UiStrings["catalog"];
}) {
  const { nodes, width, height } = layout(graph);
  const byId = new Map(nodes.map((n) => [n.id, n]));
  const titleId = `graph-${graph.path.replace(/[^a-z0-9]/gi, "-")}`;

  return (
    <figure className="wf-graph">
      <figcaption className="wf-graph__caption">
        <code>{graph.path}</code>
        <span className="wf-graph__name">{graph.name}</span>
        <span className="muted">
          {ui.triggers}: {graph.triggers.join(", ")} ·{" "}
          {count(graph.jobs.length, ui.jobs)}
        </span>
      </figcaption>
      <div
        className="wf-graph__scroll"
        tabIndex={0}
        role="group"
        aria-labelledby={titleId}
      >
        <svg
          className="wf-graph__svg"
          viewBox={`0 0 ${width} ${height}`}
          width={width}
          height={height}
          role="img"
          aria-labelledby={titleId}
        >
          {/* A single string child: React 19 gives <title> special handling. */}
          <title
            id={titleId}
          >{`${graph.name}: ${graph.jobs.map((j) => j.label).join(", ")}`}</title>
          {nodes.flatMap((node) =>
            node.needs.map((dep) => {
              const from = byId.get(dep);
              if (!from) return null;
              const x1 = from.x + NODE_W;
              const y1 = from.y + NODE_H / 2;
              const x2 = node.x;
              const y2 = node.y + NODE_H / 2;
              const mid = (x1 + x2) / 2;
              return (
                <path
                  key={`${dep}->${node.id}`}
                  className="wf-graph__edge"
                  d={`M ${x1} ${y1} C ${mid} ${y1}, ${mid} ${y2}, ${x2} ${y2}`}
                />
              );
            }),
          )}
          {nodes.map((node) => (
            <g
              key={node.id}
              className={[
                "wf-graph__node",
                node.kind === "reusable" ? "wf-graph__node--reusable" : "",
                node.environment ? "wf-graph__node--env" : "",
                node.conditional ? "wf-graph__node--conditional" : "",
              ].join(" ")}
              transform={`translate(${node.x} ${node.y})`}
            >
              <title>{`${node.label} (${node.id})`}</title>
              <rect width={NODE_W} height={NODE_H} rx={8} />
              <text x={12} y={24} className="wf-graph__label">
                {truncate(node.label)}
              </text>
              <text x={12} y={44} className="wf-graph__meta">
                {truncate(subtitle(node, ui))}
              </text>
              {node.conditional ? (
                <text
                  x={NODE_W - 10}
                  y={18}
                  textAnchor="end"
                  className="wf-graph__flag"
                >
                  if
                </text>
              ) : null}
            </g>
          ))}
        </svg>
      </div>
      <details className="wf-graph__list">
        <summary>{count(graph.jobs.length, ui.jobs)}</summary>
        <ol>
          {[...graph.jobs]
            .sort((a, b) => a.level - b.level)
            .map((job) => (
              <li key={job.id}>
                <strong>{job.label}</strong> <code>{job.id}</code>
                {job.needs.length > 0 ? (
                  <>
                    {" "}
                    — {ui.needs}{" "}
                    {job.needs.map((n) => byId.get(n)?.label ?? n).join(", ")}
                  </>
                ) : null}
                {job.kind === "reusable" ? <> · {ui.reusable}</> : null}
                {job.environment ? (
                  <>
                    {" "}
                    · {ui.environment} <code>{job.environment}</code>
                  </>
                ) : null}
                {job.conditional ? <> · {ui.conditional}</> : null}
              </li>
            ))}
        </ol>
      </details>
    </figure>
  );
}
