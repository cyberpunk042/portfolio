import { useEffect } from "react";
import { FILE_ATTR, filePromptFor, filledAskHref } from "./askAi";
import { useLocale } from "../i18n/use-locale";

/**
 * Fills each file link's href with its prompt once the page has hydrated.
 * The build-time href carries a short placeholder instead: the enterprise
 * stack pages hold 124 files, and a prompt in every link added about
 * 100 KB of HTML to each of them, over the 400 KB page budget
 * (docs/catalog/file-delivery-design.md §6.8). The prompt is rebuilt here
 * from the file's path (data-ask-file on the file's <details>) and its
 * anchor (the <details> id, which is the file's fragment anchor), so the
 * page pays one short attribute per file instead of a prompt per link.
 *
 * Hydration runs before any press can land, so a real click always carries
 * the prompt; without JavaScript the links still open a new chat with the
 * placeholder. Re-runs on every navigation: client-side routing replaces
 * the DOM.
 */
export function useFileAskPrompts(deps: unknown[]) {
  const { locale } = useLocale();
  useEffect(() => {
    const links = document.querySelectorAll<HTMLAnchorElement>(
      "a.file__explain-link",
    );
    for (const link of links) {
      const details = link.closest(`details[${FILE_ATTR}]`);
      const file = details?.getAttribute(FILE_ATTR);
      if (!file || !details?.id) continue;
      const prompt = filePromptFor(
        locale,
        `${window.location.origin}${window.location.pathname}#${details.id}`,
        file,
      );
      link.href = filledAskHref(link.href, prompt);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [locale, ...deps]);
}
