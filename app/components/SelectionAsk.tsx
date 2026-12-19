import { useEffect, useLayoutEffect, useRef, useState } from "react";
import { useLocale } from "../i18n/use-locale";
import { askUrl, MIN_QUOTE, promptFor, type Assistant } from "./askAi";

/** Where the selection is, in document coordinates, and what to ask. */
interface Anchor {
  top: number;
  bottom: number;
  centre: number;
  prompt: string;
}

/** Elements whose id makes a meaningful link target: headings and sections. */
const TARGETS =
  "h1[id], h2[id], h3[id], h4[id], h5[id], h6[id], section[id], article[id], details[id]";

/**
 * The page's address, pointing at the heading or section the passage sits
 * in: the last target that starts before the selection, or contains it.
 */
function referenceUrl(range: Range, main: HTMLElement): string {
  const { origin, pathname } = window.location;
  const start = range.startContainer;
  let id: string | null = null;
  for (const element of main.querySelectorAll<HTMLElement>(TARGETS)) {
    const position = element.compareDocumentPosition(start);
    const before =
      position & Node.DOCUMENT_POSITION_FOLLOWING ||
      position & Node.DOCUMENT_POSITION_CONTAINED_BY;
    if (!before) break;
    id = element.id;
  }
  return `${origin}${pathname}${id ? `#${encodeURIComponent(id)}` : ""}`;
}

/** The selection in <main> worth asking about, or null. */
function readSelection(locale: "en" | "fr"): Anchor | null {
  const selection = document.getSelection();
  const main = document.getElementById("main");
  if (!selection || selection.isCollapsed || !selection.rangeCount || !main)
    return null;
  const range = selection.getRangeAt(0);
  if (!main.contains(range.commonAncestorContainer)) return null;
  const text = selection.toString();
  if (text.trim().length < MIN_QUOTE) return null;
  const rect = range.getBoundingClientRect();
  if (rect.width === 0 && rect.height === 0) return null;
  return {
    top: rect.top + window.scrollY,
    bottom: rect.bottom + window.scrollY,
    centre: rect.left + rect.width / 2 + window.scrollX,
    prompt: promptFor(locale, referenceUrl(range, main), text),
  };
}

/** Gap between the selection and the toolbar, and the viewport edge. */
const GAP = 8;

/**
 * A small toolbar over selected text in the page content: "Ask Claude" and
 * "Ask ChatGPT" open the assistant in a new tab with the passage and the
 * page's address pre-filled (askAi.ts). It never takes focus or blocks the
 * page; Escape or a new selection dismisses it. On touch screens it sits
 * under the selection, where it does not cover the system's own menu.
 */
export function SelectionAsk() {
  const { locale, ui } = useLocale();
  const [anchor, setAnchor] = useState<Anchor | null>(null);
  const toolbar = useRef<HTMLDivElement>(null);

  useEffect(() => {
    let timer: ReturnType<typeof setTimeout> | undefined;
    let pointerDown = false;
    const update = () => {
      setAnchor(readSelection(locale));
    };
    // While the mouse is selecting, wait for it to be released: the
    // toolbar appears once, where the selection ends up.
    const schedule = () => {
      clearTimeout(timer);
      if (!pointerDown) timer = setTimeout(update, 120);
    };
    const onPointerDown = (event: PointerEvent) => {
      if (toolbar.current?.contains(event.target as Node)) return;
      pointerDown = true;
    };
    const onPointerUp = () => {
      pointerDown = false;
      schedule();
    };
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        clearTimeout(timer);
        setAnchor(null);
      }
    };
    document.addEventListener("selectionchange", schedule);
    document.addEventListener("pointerdown", onPointerDown);
    document.addEventListener("pointerup", onPointerUp);
    document.addEventListener("pointercancel", onPointerUp);
    document.addEventListener("keydown", onKeyDown);
    window.addEventListener("resize", schedule);
    // A selection made before this ran (while the page was hydrating) counts.
    schedule();
    return () => {
      clearTimeout(timer);
      document.removeEventListener("selectionchange", schedule);
      document.removeEventListener("pointerdown", onPointerDown);
      document.removeEventListener("pointerup", onPointerUp);
      document.removeEventListener("pointercancel", onPointerUp);
      document.removeEventListener("keydown", onKeyDown);
      window.removeEventListener("resize", schedule);
    };
  }, [locale]);

  // Placed before paint: centred on the selection, kept inside the
  // viewport's width; above it, or under it on touch screens and when
  // there is no room above.
  useLayoutEffect(() => {
    const element = toolbar.current;
    if (!element || !anchor) return;
    const { offsetWidth: width, offsetHeight: height } = element;
    const minLeft = window.scrollX + GAP;
    const maxLeft =
      window.scrollX + document.documentElement.clientWidth - width - GAP;
    const left = Math.min(
      Math.max(anchor.centre - width / 2, minLeft),
      maxLeft,
    );
    const coarse = window.matchMedia("(pointer: coarse)").matches;
    const roomAbove = anchor.top - window.scrollY - height - GAP > 64;
    const top =
      !coarse && roomAbove ? anchor.top - height - GAP : anchor.bottom + GAP;
    element.style.left = `${String(Math.max(left, minLeft))}px`;
    element.style.top = `${String(top)}px`;
  }, [anchor]);

  if (!anchor) return null;
  const strings = ui.selectionAsk;
  const link = (assistant: Assistant, label: string) => (
    <a
      href={askUrl(assistant, anchor.prompt)}
      target="_blank"
      rel="noopener noreferrer"
      className="selection-ask__link"
      aria-label={`${label} (${strings.newTab})`}
    >
      {label}
      <span aria-hidden="true"> ↗</span>
    </a>
  );
  return (
    <div
      ref={toolbar}
      className="selection-ask"
      role="group"
      aria-label={strings.label}
      // Keep the selection: a press on the toolbar must not clear it.
      onMouseDown={(event) => {
        event.preventDefault();
      }}
    >
      {link("claude", strings.claude)}
      {link("chatgpt", strings.chatgpt)}
    </div>
  );
}
