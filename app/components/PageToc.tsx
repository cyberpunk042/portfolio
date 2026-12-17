import { useEffect, useState } from "react";

export interface TocItem {
  id: string;
  label: string;
  children?: readonly { id: string; label: string }[];
}

/** Distance below the viewport top at which a heading counts as "reached". */
function readingLine(): number {
  const header = document.querySelector(".site-header");
  const sticky = header && getComputedStyle(header).position === "sticky";
  return (sticky ? header.getBoundingClientRect().height : 0) + 24;
}

/**
 * Id of the last listed heading that has scrolled past the reading line.
 * A scroll check rather than an IntersectionObserver threshold: sections here
 * are often taller than the viewport, which threshold-based observers lose.
 */
function useActiveSection(ids: readonly string[]): string | null {
  const [active, setActive] = useState<string | null>(null);
  const key = ids.join(" ");

  useEffect(() => {
    const targets = key
      .split(" ")
      .map((id) => document.getElementById(id))
      .filter((el): el is HTMLElement => el !== null);
    let frame = 0;
    const update = () => {
      frame = 0;
      const line = readingLine();
      let current: string | null = null;
      for (const el of targets) {
        if (el.getBoundingClientRect().top - line <= 0) current = el.id;
        else break;
      }
      // At the very bottom the last headings can never reach the reading
      // line: the last one in view is what the reader is looking at.
      const doc = document.documentElement;
      if (window.innerHeight + window.scrollY >= doc.scrollHeight - 2) {
        const inView = targets.filter(
          (el) => el.getBoundingClientRect().top < window.innerHeight,
        );
        current = inView.at(-1)?.id ?? current;
      }
      setActive(current);
    };
    const onScroll = () => {
      if (frame === 0) frame = requestAnimationFrame(update);
    };
    update();
    window.addEventListener("scroll", onScroll, { passive: true });
    window.addEventListener("resize", onScroll, { passive: true });
    return () => {
      if (frame !== 0) cancelAnimationFrame(frame);
      window.removeEventListener("scroll", onScroll);
      window.removeEventListener("resize", onScroll);
    };
  }, [key]);

  return active;
}

/**
 * "On this page" list with the current section highlighted (UX-3). Without
 * JavaScript it is a plain list of jump links.
 */
export function PageToc({
  label,
  items,
}: {
  label: string;
  items: readonly TocItem[];
}) {
  const ids = items.flatMap((i) => [
    i.id,
    ...(i.children ?? []).map((c) => c.id),
  ]);
  const active = useActiveSection(ids);
  const activeTop =
    items.find(
      (i) => i.id === active || (i.children ?? []).some((c) => c.id === active),
    )?.id ?? null;

  return (
    <nav className="page-toc" aria-label={label}>
      <p className="rail__title" aria-hidden="true">
        {label}
      </p>
      <ol>
        {items.map((item) => (
          <li key={item.id}>
            <a
              href={`#${item.id}`}
              aria-current={active === item.id ? "location" : undefined}
              className={
                activeTop === item.id && active !== item.id
                  ? "page-toc__ancestor"
                  : undefined
              }
            >
              {item.label}
            </a>
            {item.children && item.children.length > 0 ? (
              <ol>
                {item.children.map((c) => (
                  <li key={c.id}>
                    <a
                      href={`#${c.id}`}
                      aria-current={active === c.id ? "location" : undefined}
                    >
                      {c.label}
                    </a>
                  </li>
                ))}
              </ol>
            ) : null}
          </li>
        ))}
      </ol>
    </nav>
  );
}
