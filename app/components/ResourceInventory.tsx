import { Fragment } from "react";
import { count, type Plural } from "../i18n/ui";

interface ResourceCount {
  type: string;
  count: number;
}

export interface InventoryModule {
  name: string;
  source: string;
  dir: string | null;
  resources: ResourceCount[];
  dataSources: number;
  modules: InventoryModule[];
  total: number;
}

export interface InventoryRoot {
  path: string;
  resources: ResourceCount[];
  dataSources: number;
  modules: InventoryModule[];
  total: number;
}

interface Labels {
  declaredHere: string;
  remoteModule: string;
  resources: Plural;
  dataSources: Plural;
  modules: Plural;
}

/** Stable anchor of a root, for the page's table of contents. */
export function rootAnchor(path: string): string {
  return `root-${path.replace(/[^a-z0-9]+/gi, "-").toLowerCase()}`;
}

/**
 * Splits a Terraform type name after each underscore, so that a long name
 * such as `google_compute_global_network_endpoint_group` can wrap on a
 * narrow screen at a word boundary instead of overflowing the page.
 */
export function typeSegments(type: string): string[] {
  return type.split(/(?<=_)/);
}

function Types({ items }: { items: ResourceCount[] }) {
  if (items.length === 0) return null;
  return (
    <ul className="inventory__types">
      {items.map((r) => (
        <li key={r.type}>
          <code>
            {typeSegments(r.type).map((segment, i) => (
              <Fragment key={i}>
                {i > 0 ? <wbr /> : null}
                {segment}
              </Fragment>
            ))}
          </code>
          {r.count > 1 ? (
            <span className="inventory__count"> × {r.count}</span>
          ) : null}
        </li>
      ))}
    </ul>
  );
}

function Summary({
  total,
  dataSources,
  labels,
}: {
  total: number;
  dataSources: number;
  labels: Labels;
}) {
  // Every count shown is ≥ 1 (see count()): a root that only reads data
  // shows its data sources alone.
  const parts = [
    total > 0 ? count(total, labels.resources) : null,
    dataSources > 0 ? count(dataSources, labels.dataSources) : null,
  ].filter((p) => p !== null);
  return <span className="muted">{parts.join(" · ")}</span>;
}

function Modules({
  items,
  labels,
}: {
  items: InventoryModule[];
  labels: Labels;
}) {
  if (items.length === 0) return null;
  return (
    <ul className="inventory__modules">
      {items.map((m) => {
        const label = (
          <>
            <code>module.{m.name}</code>
            <span aria-hidden="true"> → </span>
            <code>{m.dir ?? m.source}</code>
          </>
        );
        return (
          <li key={m.name}>
            {m.dir === null ? (
              <p className="inventory__module">
                {label} <span className="muted">({labels.remoteModule})</span>
              </p>
            ) : (
              <details className="inventory__details">
                <summary className="inventory__module">
                  {label}{" "}
                  <Summary
                    total={m.total}
                    dataSources={m.dataSources}
                    labels={labels}
                  />
                </summary>
                <Types items={m.resources} />
                <Modules items={m.modules} labels={labels} />
              </details>
            )}
          </li>
        );
      })}
    </ul>
  );
}

/**
 * Terraform roots of a stack and what each declares, directly and through
 * its modules (built at prerender time by infrastructure.server.ts).
 */
export function ResourceInventory({
  roots,
  labels,
}: {
  roots: InventoryRoot[];
  labels: Labels;
}) {
  return (
    <ol className="inventory">
      {roots.map((root) => (
        <li
          key={root.path}
          id={rootAnchor(root.path)}
          className="inventory__root"
        >
          <h3 className="inventory__title">
            <code>{root.path}/</code>
            <span className="muted">
              {count(root.total, labels.resources)}
              {root.modules.length > 0
                ? ` · ${count(root.modules.length, labels.modules)}`
                : ""}
            </span>
          </h3>
          {root.resources.length > 0 || root.dataSources > 0 ? (
            <div className="inventory__own">
              <p className="inventory__module">
                {labels.declaredHere}{" "}
                <Summary
                  total={root.resources.reduce((n, r) => n + r.count, 0)}
                  dataSources={root.dataSources}
                  labels={labels}
                />
              </p>
              <Types items={root.resources} />
            </div>
          ) : null}
          <Modules items={root.modules} labels={labels} />
        </li>
      ))}
    </ol>
  );
}
