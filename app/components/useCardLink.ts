/**
 * A whole card that opens its link, while its text stays selectable.
 *
 * The usual trick, a pseudo-element of the heading link stretched over the
 * card, makes every press land on the link: text cannot be selected (to
 * copy it, to have it read aloud, or to ask an assistant about it), and a
 * drag starts dragging the link instead. Here the heading link stays the
 * card's only link and only tab stop, and a click anywhere else on the card
 * follows it, unless the reader was selecting text ("the redundant click
 * event", Inclusive Components, Cards).
 *
 * Without JavaScript, the heading link works as usual.
 */
import { useRef, type MouseEvent } from "react";

/** Elements that do their own thing on click. */
const INTERACTIVE = "a, button, input, select, textarea, summary, label";

/** True when the press was a text selection inside the card, not a click. */
function wasSelecting(card: HTMLElement): boolean {
  const selection = window.getSelection();
  if (!selection || selection.isCollapsed) return false;
  return (
    card.contains(selection.anchorNode) || card.contains(selection.focusNode)
  );
}

/** Opens the link in a new tab, as a modified click on the link would. */
function openInNewTab(link: HTMLAnchorElement) {
  window.open(link.href, "_blank", "noopener");
}

export function useCardLink<Card extends HTMLElement>() {
  const link = useRef<HTMLAnchorElement>(null);

  const follow = (event: MouseEvent<Card>, newTab: boolean) => {
    const anchor = link.current;
    if (!anchor || event.defaultPrevented) return;
    if ((event.target as Element).closest(INTERACTIVE)) return;
    if (wasSelecting(event.currentTarget)) return;
    if (newTab) openInNewTab(anchor);
    else anchor.click(); // the router's link: client navigation, no reload
  };

  return {
    link,
    card: {
      onClick: (event: MouseEvent<Card>) => {
        if (event.button !== 0) return;
        follow(event, event.metaKey || event.ctrlKey || event.shiftKey);
      },
      // Middle button: a new tab, as on any link.
      onAuxClick: (event: MouseEvent<Card>) => {
        if (event.button === 1) follow(event, true);
      },
    },
  };
}
