import { Link, useNavigate } from "react-router";
import { CARRY_KEY, readCurrentSection } from "./carrySection";

interface Props {
  caption: string;
  /** Unit of the column headers ("Engineers"). */
  unit: string;
  disciplines: readonly { id: string; title: string }[];
  tiers: readonly { id: string; label: string; headcount: string }[];
  current: { discipline: string; tier: string };
  /** Page of a cell. */
  pathFor: (discipline: string, tier: string) => string;
  /**
   * "discipline/tier" of the cells that have a page; every cell when absent.
   * Others render as an inert, labelled square, so the grid keeps its shape.
   */
  available?: readonly string[];
  /** Accessible suffix of an inert cell ("not published yet"). */
  unavailableLabel?: string;
}

/**
 * Discipline × company-size grid: every pipeline of the catalogue is one
 * click away from any other (UX-2). Rows and columns are real table headers,
 * so each cell is announced with both; the link text adds them explicitly.
 *
 * Switching keeps the reader's place: a plain click carries the section
 * being read, and the new page opens on its counterpart (PageToc,
 * carrySection.ts) instead of at the top. Modified clicks (new tab, new
 * window) and clicks above the first section behave as ordinary links.
 */
export function CatalogSwitcher({
  caption,
  unit,
  disciplines,
  tiers,
  current,
  pathFor,
  available,
  unavailableLabel = "",
}: Props) {
  const navigate = useNavigate();
  const keepSection = (to: string) => (event: React.MouseEvent) => {
    if (event.defaultPrevented || event.button !== 0) return;
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey)
      return;
    const section = readCurrentSection(document);
    if (!section) return;
    event.preventDefault();
    // The new page scrolls itself; without preventScrollReset,
    // <ScrollRestoration> would send it back to the top afterwards.
    void navigate(to, {
      state: { [CARRY_KEY]: section },
      preventScrollReset: true,
    });
  };
  return (
    <nav className="switcher" aria-label={caption}>
      <p className="rail__title" aria-hidden="true">
        {caption}
      </p>
      <table>
        <thead>
          <tr>
            <td className="switcher__unit">{unit}</td>
            {/* Size ranges fit in both languages; the tier name stays in the
                accessible name of the header and of every cell. */}
            {tiers.map((t) => (
              <th key={t.id} scope="col" title={t.label}>
                <span className="visually-hidden">{t.label}, </span>
                {t.headcount}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {disciplines.map((d) => (
            <tr key={d.id}>
              <th scope="row">{d.title}</th>
              {tiers.map((t) => {
                const isCurrent =
                  d.id === current.discipline && t.id === current.tier;
                const enabled = available?.includes(`${d.id}/${t.id}`) ?? true;
                return (
                  <td key={t.id}>
                    {enabled ? (
                      <Link
                        to={pathFor(d.id, t.id)}
                        onClick={keepSection(pathFor(d.id, t.id))}
                        className="switcher__cell"
                        aria-current={isCurrent ? "page" : undefined}
                        title={`${d.title} · ${t.label}`}
                      >
                        <span className="visually-hidden">
                          {d.title}, {t.label}
                        </span>
                      </Link>
                    ) : (
                      <span
                        className="switcher__cell switcher__cell--empty"
                        title={`${d.title} · ${t.label} · ${unavailableLabel}`}
                      >
                        <span className="visually-hidden">
                          {d.title}, {t.label}, {unavailableLabel}
                        </span>
                      </span>
                    )}
                  </td>
                );
              })}
            </tr>
          ))}
        </tbody>
      </table>
    </nav>
  );
}
