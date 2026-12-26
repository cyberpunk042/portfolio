import type { Bar, FlowGroup, Picture, Rewrite } from "../content/types";

/** Address of a picture under public/images/projects. */
export function pictureUrl(file: string): string {
  return `${import.meta.env.BASE_URL}images/projects/${file}`;
}

/** A real screen in a drawn window, phone or terminal. Opens at full size. */
export function Framed({
  picture,
  eager = false,
}: {
  picture: Picture;
  eager?: boolean;
}) {
  const url = pictureUrl(picture.file);
  return (
    <a className={`frame frame--${picture.frame}`} href={url}>
      {picture.frame === "phone" ? null : (
        <span className="frame__bar" aria-hidden="true">
          <i />
          <i />
          <i />
        </span>
      )}
      <img
        src={url}
        alt={picture.alt}
        width={picture.width}
        height={picture.height}
        loading={eager ? "eager" : "lazy"}
        decoding="async"
      />
    </a>
  );
}

/** A window with a phone in front of it. */
export function Showcase({
  main,
  phone,
  caption,
}: {
  main: Picture;
  phone: Picture;
  caption: string;
}) {
  return (
    <figure className="visual showcase">
      <div className="showcase__stage">
        <Framed picture={main} eager />
        <Framed picture={phone} eager />
      </div>
      <figcaption>{caption}</figcaption>
    </figure>
  );
}

export function Gallery({
  items,
}: {
  items: readonly { picture: Picture; caption: string }[];
}) {
  return (
    <div
      className={`visual gallery${items.length === 1 ? " gallery--one" : ""}`}
    >
      {items.map((item) => (
        <figure key={item.picture.file}>
          <Framed picture={item.picture} />
          <figcaption>{item.caption}</figcaption>
        </figure>
      ))}
    </div>
  );
}

/** What was written beside what became of it, one sentence a row. */
export function RewriteTable({
  columns,
  rows,
  caption,
}: {
  columns: readonly [string, string];
  rows: readonly Rewrite[];
  caption: string;
}) {
  return (
    <figure className="visual rewrite">
      <table>
        <thead>
          <tr>
            <th scope="col">{columns[0]}</th>
            <th scope="col">{columns[1]}</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => (
            <tr key={row.written}>
              <td lang="en">
                <Marked
                  text={row.written}
                  {...(row.mark ? { mark: row.mark } : {})}
                />
              </td>
              <td>
                <span className="rewrite__kind">{row.kind}</span>
                <span lang="en">{row.report}</span>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
      <figcaption>{caption}</figcaption>
    </figure>
  );
}

function Marked({ text, mark }: { text: string; mark?: string }) {
  const at = mark ? text.indexOf(mark) : -1;
  if (!mark || at < 0) return text;
  return (
    <>
      {text.slice(0, at)}
      <mark>{mark}</mark>
      {text.slice(at + mark.length)}
    </>
  );
}

/** Magnitudes of one measure. Every bar carries its value, so no axis. Their
    length is an attribute because the CSP refuses inline styles. */
export function Bars({
  title,
  items,
  caption,
}: {
  title: string;
  items: readonly Bar[];
  caption: string;
}) {
  const most = Math.max(...items.map((i) => i.value));
  return (
    <figure className="visual bars">
      <p className="bars__title">{title}</p>
      <dl>
        {items.map((item) => (
          <div key={item.label} className={item.strong ? "bars__strong" : ""}>
            <dt>{item.label}</dt>
            <dd>
              <svg
                className="bars__bar"
                width={`${String((item.value / most) * 100)}%`}
                aria-hidden="true"
              />
              <span className="bars__value">{item.value}</span>
            </dd>
          </div>
        ))}
      </dl>
      <figcaption>{caption}</figcaption>
    </figure>
  );
}

/** How the parts hang together, from left to right (top to bottom on a phone). */
export function Flow({
  groups,
  caption,
}: {
  groups: readonly FlowGroup[];
  caption: string;
}) {
  return (
    <figure className="visual flow">
      <ol>
        {groups.map((group) => (
          <li key={group.label} className={group.strong ? "flow__strong" : ""}>
            <p>{group.label}</p>
            <ul>
              {group.parts.map((part) => (
                <li key={part.label}>
                  <strong>{part.label}</strong>
                  <span>{part.text}</span>
                </li>
              ))}
            </ul>
          </li>
        ))}
      </ol>
      <figcaption>{caption}</figcaption>
    </figure>
  );
}
