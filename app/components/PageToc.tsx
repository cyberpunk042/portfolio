import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { NavigationType, useLocation, useNavigationType } from "react-router";
import {
  CARRY_KEY,
  resolveCarriedSection,
  type CarriedSection,
} from "./carrySection";

export interface TocItem {
  id: string;
  label: string;
  children?: readonly { id: string; label: string }[];
}

/**
 * Distance below the viewport top at which a heading counts as "reached":
 * below the sticky header and, on narrow screens, the section bar (UX-16).
 * The bar is measured even while it is not shown yet, so the line does not
 * move when it appears.
 */
function readingLine(): number {
  const header = document.querySelector(".site-header");
  const sticky = header && getComputedStyle(header).position === "sticky";
  const bar = document.querySelector(".section-bar");
  return (
    (sticky ? header.getBoundingClientRect().height : 0) +
    (bar ? bar.getBoundingClientRect().height : 0) +
    24
  );
}

/**
 * Id of the last listed heading that has scrolled past the reading line.
 * A scroll check rather than an IntersectionObserver threshold: sections here
 * are often taller than the viewport, which threshold-based observers lose.
 *
 * The headings are looked up by id on every check, never kept: many READMEs
 * share one outline, so the catalogue switcher can open a page with the very
 * same ids while React replaces the elements behind them. A kept element is
 * then detached, reads as top 0, and every heading looks passed. For the same
 * reason the check runs again whenever the page changes (`pageKey`, the
 * pathname: a jump to a section of the same page needs no new listeners).
 */
function useActiveSection(
  ids: readonly string[],
  pageKey: string,
): string | null {
  const [active, setActive] = useState<string | null>(null);
  const key = ids.join(" ");

  useEffect(() => {
    const listed = key.split(" ");
    let frame = 0;
    const update = () => {
      frame = 0;
      const targets = listed
        .map((id) => document.getElementById(id))
        .filter((el): el is HTMLElement => el !== null);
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
  }, [key, pageKey]);

  return active;
}

function TocList({
  items,
  active,
}: {
  items: readonly TocItem[];
  active: string | null;
}) {
  const activeTop = topOf(items, active)?.id ?? null;
  return (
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
  );
}

/** Top-level entry that is, or contains, the active section. */
function topOf(items: readonly TocItem[], active: string | null) {
  return items.find(
    (i) => i.id === active || (i.children ?? []).some((c) => c.id === active),
  );
}

/**
 * Narrow screens (UX-16): a bar fixed under the header that names the
 * current section and opens the page's contents in a popover (Escape and a
 * tap outside close it; the browser wires aria-expanded). Shown once the
 * reader has scrolled into the page; hidden on wide screens, where the rail
 * itself is sticky. Without JavaScript it never shows.
 */
function SectionBar({
  label,
  currentLabel,
  items,
  active,
}: {
  label: string;
  currentLabel: string;
  items: readonly TocItem[];
  active: string | null;
}) {
  const panel = useRef<HTMLDivElement>(null);
  // On opening, bring the current entry into the panel's view.
  useEffect(() => {
    const element = panel.current;
    if (!element) return;
    const onToggle = () => {
      if (!element.matches(":popover-open")) return;
      element
        .querySelector('[aria-current="location"]')
        ?.scrollIntoView({ block: "nearest" });
    };
    element.addEventListener("toggle", onToggle);
    return () => {
      element.removeEventListener("toggle", onToggle);
    };
  }, []);
  const top = topOf(items, active);
  const child =
    top && top.id !== active
      ? top.children?.find((c) => c.id === active)
      : undefined;
  return (
    <div className={`section-bar${top ? " section-bar--active" : ""}`}>
      <p className="section-bar__current">
        <span className="visually-hidden">{currentLabel}: </span>
        {top ? top.label : null}
        {child ? (
          <>
            <span aria-hidden="true"> › </span>
            <span className="visually-hidden">, </span>
            {child.label}
          </>
        ) : null}
      </p>
      <button
        type="button"
        className="section-bar__button"
        popoverTarget="section-bar-contents"
      >
        {label}
      </button>
      <div
        ref={panel}
        id="section-bar-contents"
        className="section-bar__panel page-toc"
        popover="auto"
        aria-label={label}
        onClick={(event) => {
          // A followed link closes the panel; the browser then scrolls.
          if ((event.target as Element).closest("a"))
            panel.current?.hidePopover();
        }}
      >
        <TocList items={items} active={active} />
      </div>
    </div>
  );
}

/**
 * After the catalogue switcher opened this page, scroll to the counterpart of
 * the section the reader was on (carrySection.ts). Before paint, so the top
 * of the page never flashes. Only on that forward navigation: Back and
 * Forward keep <ScrollRestoration>'s saved position, and every other
 * navigation carries no section.
 */
function useCarriedSection(items: readonly TocItem[]) {
  const location = useLocation();
  const navigationType = useNavigationType();
  // Once per navigation: a later render of the same page never scrolls.
  const handled = useRef<string | null>(null);
  useLayoutEffect(() => {
    if (handled.current === location.key) return;
    handled.current = location.key;
    if (navigationType === NavigationType.Pop) return;
    const state = location.state as Record<string, unknown> | null;
    const carried = state?.[CARRY_KEY] as CarriedSection | undefined;
    if (!carried) return;
    const id = resolveCarriedSection(items, carried);
    const target = id ? document.getElementById(id) : null;
    // The switcher asked the router not to reset the scroll: without a
    // counterpart, the top of the page is the right place.
    if (target) target.scrollIntoView({ block: "start" });
    else window.scrollTo(0, 0);
  }, [items, location.key, location.state, navigationType]);
}

/**
 * "On this page" list with the current section highlighted (UX-3), and its
 * narrow-screen section bar (UX-16). Without JavaScript it is a plain list of
 * jump links.
 */
export function PageToc({
  label,
  currentLabel,
  items,
}: {
  label: string;
  currentLabel: string;
  items: readonly TocItem[];
}) {
  const ids = items.flatMap((i) => [
    i.id,
    ...(i.children ?? []).map((c) => c.id),
  ]);
  const active = useActiveSection(ids, useLocation().pathname);
  useCarriedSection(items);

  return (
    <>
      <nav className="page-toc" aria-label={label}>
        <p className="rail__title" aria-hidden="true">
          {label}
        </p>
        <TocList items={items} active={active} />
      </nav>
      <SectionBar
        label={label}
        currentLabel={currentLabel}
        items={items}
        active={active}
      />
    </>
  );
}
