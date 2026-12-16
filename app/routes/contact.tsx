import { IDENTITY } from "../content/identity";
import { pageContext } from "../content/index.server";
import { formatDate, UI } from "../i18n/ui";
import { pageMeta } from "../lib/seo";
import type { Route } from "./+types/contact";

export function loader({ request }: Route.LoaderArgs) {
  const { locale, content, seo } = pageContext(request);
  return {
    locale,
    seo,
    contact: content.contact,
    location: content.profile.location,
    availableFrom: content.profile.availableFrom,
  };
}

export function meta({ loaderData }: Route.MetaArgs) {
  return pageMeta({
    title: UI[loaderData.locale].nav.contact,
    description: loaderData.contact.intro,
    seo: loaderData.seo,
    locale: loaderData.locale,
  });
}

export default function Contact({ loaderData }: Route.ComponentProps) {
  const { locale, contact, location, availableFrom } = loaderData;
  const ui = UI[locale];
  return (
    <section className="page">
      <h1>{ui.nav.contact}</h1>
      <p className="lead">{contact.intro}</p>
      <dl className="facts facts--large">
        <div>
          <dt>{ui.contact.email}</dt>
          <dd>
            <a href={`mailto:${IDENTITY.email}`}>{IDENTITY.email}</a>
          </dd>
        </div>
        <div>
          <dt>{ui.contact.github}</dt>
          <dd>
            <a href={IDENTITY.github} rel="noreferrer">
              github.com/{IDENTITY.githubHandle}
            </a>
          </dd>
        </div>
        {availableFrom ? (
          <div>
            <dt>{ui.contact.availability}</dt>
            <dd>
              {ui.availableFrom}{" "}
              <time dateTime={availableFrom}>
                {formatDate(availableFrom, locale)}
              </time>
            </dd>
          </div>
        ) : null}
        <div>
          <dt>{ui.contact.location}</dt>
          <dd>{location}</dd>
        </div>
        <div>
          <dt>{ui.contact.languages}</dt>
          <dd>{contact.languages}</dd>
        </div>
      </dl>
    </section>
  );
}
