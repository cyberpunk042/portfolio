import { useEffect, type ReactNode } from "react";
import {
  Links,
  Meta,
  Outlet,
  Scripts,
  ScrollRestoration,
  isRouteErrorResponse,
  useRouteError,
} from "react-router";
import type { Route } from "./+types/root";
import { SiteFooter } from "./components/SiteFooter";
import { Breadcrumbs } from "./components/Breadcrumbs";
import { SelectionAsk } from "./components/SelectionAsk";
import { SiteHeader } from "./components/SiteHeader";
import { useFileAskPrompts } from "./components/fileAskPrompts";
import { useKeptPlace } from "./components/keepPlace";
import { useLocale } from "./i18n/use-locale";
import stylesheet from "./styles/app.css?url";

export const links: Route.LinksFunction = () => [
  { rel: "stylesheet", href: stylesheet },
  {
    rel: "icon",
    href: `${import.meta.env.BASE_URL}favicon.svg`,
    type: "image/svg+xml",
  },
];

/**
 * Document shell. Must stay locale-neutral apart from `lang`: it is also
 * rendered once into 404.html (the SPA fallback), which then hydrates under
 * any URL, English or French. Localized chrome lives in <Chrome />.
 */
export function Layout({ children }: { children: ReactNode }) {
  const { ui } = useLocale();
  // React does not patch attribute mismatches after hydrating the fallback
  // document, so keep <html lang> in sync explicitly.
  useEffect(() => {
    document.documentElement.lang = ui.htmlLang;
  }, [ui.htmlLang]);
  return (
    <html lang={ui.htmlLang}>
      <head>
        <meta charSet="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="color-scheme" content="dark light" />
        <meta name="referrer" content="strict-origin-when-cross-origin" />
        <Meta />
        <Links />
      </head>
      <body>
        {children}
        <ScrollRestoration />
        <Scripts />
      </body>
    </html>
  );
}

function Chrome({ children }: { children: ReactNode }) {
  const { ui } = useLocale();
  // After a language switch, the new page opens where the reader was.
  useKeptPlace();
  // The file links' prompts move into their hrefs once hydrated (see
  // fileAskPrompts.ts); re-runs on every navigation.
  useFileAskPrompts([children]);
  return (
    <>
      <a className="skip-link" href="#main">
        {ui.skipToContent}
      </a>
      <SiteHeader />
      <Breadcrumbs />
      <main id="main" className="container" tabIndex={-1}>
        {children}
      </main>
      <SiteFooter />
      <SelectionAsk />
    </>
  );
}

export default function App() {
  return (
    <Chrome>
      <Outlet />
    </Chrome>
  );
}

/** Shown in the SPA fallback (404.html) until the client router takes over. */
export function HydrateFallback() {
  return <main id="main" className="container" aria-busy="true" />;
}

export function ErrorBoundary() {
  const error = useRouteError();
  const { ui } = useLocale();
  const notFound = isRouteErrorResponse(error) && error.status === 404;
  const title = notFound ? ui.notFound.title : ui.error.title;
  const text = notFound ? ui.notFound.text : ui.error.text;
  return (
    <Chrome>
      <section className="page">
        <title>{title}</title>
        <h1>{title}</h1>
        <p className="lead">{text}</p>
        {import.meta.env.DEV && error instanceof Error ? (
          <pre className="code">{error.stack}</pre>
        ) : null}
      </section>
    </Chrome>
  );
}
