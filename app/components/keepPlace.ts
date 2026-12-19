/**
 * Keeping the reader's place when the language changes (EN ⇄ FR in the
 * header). Both versions of a page share their structure and their element
 * ids, but not their text: French runs longer, so the same spot sits lower
 * on the French page and a pixel offset would not land on it. The place is
 * therefore recorded relative to the ids around it, and found again on the
 * other version relative to the same ids:
 *
 * - the anchor is the last element with an id whose top has passed the
 *   reading line (the line under the sticky header and the section bar,
 *   where anchor links put a heading: the page's `scroll-padding-top`);
 *   `<main id="main">` is the first anchor, so a page without ids of its own
 *   still keeps its place;
 * - the span runs from the anchor's top to the next anchor's top (or to the
 *   end of `<main>`); the place is how far down that span the line is, as a
 *   fraction, so a span that grows with the translation keeps the spot.
 *
 * Above the first anchor, nothing is recorded and the link behaves as a
 * plain link (the new page opens at the top). Back and Forward are left to
 * <ScrollRestoration>, which saved the exact position of each page.
 *
 * The switcher in the catalogue side rail has its own carry (carrySection.ts):
 * it maps a section onto another example, whose ids differ; here the ids are
 * the same and the place is kept to the line, not to the section.
 */
import { useLayoutEffect, useRef } from "react";
import { NavigationType, useLocation, useNavigationType } from "react-router";

/** Navigation state key; the value is a Place. */
export const PLACE_KEY = "keptPlace";

/** Where the reader is: `fraction` of the way down the span after `id`. */
export interface Place {
  id: string;
  fraction: number;
}

/** An element with an id, by its top in document coordinates. */
export interface Anchor {
  id: string;
  top: number;
}

/**
 * The place of the reading line among the anchors (in document order), or
 * null above the first one. `end` closes the last span (the end of <main>).
 */
export function placeOf(
  anchors: readonly Anchor[],
  line: number,
  end: number,
): Place | null {
  const index = anchors.findLastIndex((anchor) => anchor.top <= line);
  const anchor = anchors[index];
  if (!anchor) return null;
  const spanEnd = nextTop(anchors, index) ?? end;
  const span = spanEnd - anchor.top;
  const fraction = span > 0 ? (line - anchor.top) / span : 0;
  return { id: anchor.id, fraction: Math.min(Math.max(fraction, 0), 1) };
}

/**
 * The document position the reading line must be at to show `place`, or
 * null when this page has no element with that id.
 */
export function lineFor(
  anchors: readonly Anchor[],
  place: Place,
  end: number,
): number | null {
  const index = anchors.findIndex((anchor) => anchor.id === place.id);
  const anchor = anchors[index];
  if (!anchor) return null;
  const spanEnd = nextTop(anchors, index) ?? end;
  return anchor.top + place.fraction * Math.max(spanEnd - anchor.top, 0);
}

/** The top of the first anchor below the one at `index`. */
function nextTop(anchors: readonly Anchor[], index: number) {
  const top = anchors[index]?.top ?? 0;
  return anchors.slice(index + 1).find((anchor) => anchor.top > top)?.top;
}

/**
 * The page's reading line, in pixels from the top of the viewport: the
 * document's computed `scroll-padding-top` (header, section bar and a gap,
 * as app.css sets it per breakpoint).
 */
function readingLine(doc: Document): number {
  const view = doc.defaultView;
  if (!view) return 0;
  const padding = parseFloat(
    view.getComputedStyle(doc.documentElement).scrollPaddingTop,
  );
  return Number.isFinite(padding) ? padding : 0;
}

/**
 * Elements with an id in <main> that scroll with the page: displayed, and
 * not inside a fixed or sticky box (the section bar on narrow screens, the
 * side rail), whose position does not follow the text.
 */
function collectAnchors(doc: Document, main: HTMLElement): Anchor[] {
  const view = doc.defaultView;
  if (!view) return [];
  const scrollY = view.scrollY;
  const moves = new Map<Element, boolean>();
  const scrollsWithPage = (element: Element): boolean => {
    if (element === main) return true;
    const known = moves.get(element);
    if (known !== undefined) return known;
    const position = view.getComputedStyle(element).position;
    const result =
      position !== "fixed" &&
      position !== "sticky" &&
      (element.parentElement ? scrollsWithPage(element.parentElement) : true);
    moves.set(element, result);
    return result;
  };
  const elements = [main, ...main.querySelectorAll<HTMLElement>("[id]")];
  return elements
    .filter(
      (element) =>
        element.getClientRects().length > 0 && scrollsWithPage(element),
    )
    .map((element) => ({
      id: element.id,
      top: element.getBoundingClientRect().top + scrollY,
    }));
}

/** The end of <main>, in document coordinates. */
function endOf(doc: Document, main: HTMLElement): number {
  return main.getBoundingClientRect().bottom + (doc.defaultView?.scrollY ?? 0);
}

/** The reader's place on the page, or null at the top or without <main>. */
export function readPlace(doc: Document): Place | null {
  const main = doc.getElementById("main");
  const view = doc.defaultView;
  if (!main || !view) return null;
  const line = view.scrollY + readingLine(doc);
  return placeOf(collectAnchors(doc, main), line, endOf(doc, main));
}

/**
 * Scrolls the page so the reading line is at `place`; to the top when the
 * page has no element with its id.
 */
export function restorePlace(doc: Document, place: Place): void {
  const main = doc.getElementById("main");
  const view = doc.defaultView;
  if (!view) return;
  const line = main
    ? lineFor(collectAnchors(doc, main), place, endOf(doc, main))
    : null;
  const top = line === null ? 0 : Math.max(line - readingLine(doc), 0);
  view.scrollTo({ top, left: view.scrollX, behavior: "instant" });
}

/** Reads a Place from navigation state, ignoring anything malformed. */
export function placeFromState(state: unknown): Place | null {
  if (!state || typeof state !== "object") return null;
  const value = (state as Record<string, unknown>)[PLACE_KEY];
  if (!value || typeof value !== "object") return null;
  const { id, fraction } = value as Record<string, unknown>;
  if (typeof id !== "string" || typeof fraction !== "number") return null;
  if (!Number.isFinite(fraction)) return null;
  return { id, fraction: Math.min(Math.max(fraction, 0), 1) };
}

/**
 * Once per navigation that carries a place (a language switch), scrolls the
 * new page to it before the browser paints. Mounted once, in the layout
 * around every page. A reload or Back/Forward to that entry (a POP) is left
 * to <ScrollRestoration>.
 */
export function useKeptPlace(): void {
  const location = useLocation();
  const navigationType = useNavigationType();
  const handled = useRef<string | null>(null);
  useLayoutEffect(() => {
    if (handled.current === location.key) return;
    handled.current = location.key;
    if (navigationType === NavigationType.Pop) return;
    const place = placeFromState(location.state);
    if (place) restorePlace(document, place);
  }, [location.key, location.state, navigationType]);
}
