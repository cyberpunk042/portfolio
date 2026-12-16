import { useLocation } from "react-router";
import type { Locale } from "../content/types";
import { localeFromPathname } from "../routes.manifest";
import { UI, type UiStrings } from "./ui";

/** Locale is encoded in the URL ("/fr/..."), never in client state, so the
 * prerendered HTML and the hydrated app always agree. */
export function useLocale(): { locale: Locale; ui: UiStrings } {
  const { pathname } = useLocation();
  const locale = localeFromPathname(pathname);
  return { locale, ui: UI[locale] };
}
