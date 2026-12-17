import { Link } from "react-router";
import type { Locale } from "../content/types";
import { pipelinePath } from "../routes.manifest";

interface Props {
  locale: Locale;
  caption: string;
  /** Unit of the column headers ("Engineers"). */
  unit: string;
  disciplines: readonly { id: string; title: string }[];
  tiers: readonly { id: string; label: string; headcount: string }[];
  current: { discipline: string; tier: string };
}

/**
 * Discipline × company-size grid: every pipeline of the catalogue is one
 * click away from any other (UX-2). Rows and columns are real table headers,
 * so each cell is announced with both; the link text adds them explicitly.
 */
export function CatalogSwitcher({
  locale,
  caption,
  unit,
  disciplines,
  tiers,
  current,
}: Props) {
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
                return (
                  <td key={t.id}>
                    <Link
                      to={pipelinePath(locale, d.id, t.id)}
                      className="switcher__cell"
                      aria-current={isCurrent ? "page" : undefined}
                      title={`${d.title} · ${t.label}`}
                    >
                      <span className="visually-hidden">
                        {d.title}, {t.label}
                      </span>
                    </Link>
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
