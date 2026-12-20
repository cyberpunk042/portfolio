# Integrations

## API

- The Ledgerly API is available on the Team plan.
- API keys are created per user in Settings → API and carry that user's role.
- The API accepts up to 60 requests per minute per key. Requests above that
  receive HTTP status 429.

## Webhooks

- Webhooks notify an HTTPS address when an invoice is sent, viewed, paid or
  overdue.
- A delivery that fails is retried 5 times over 24 hours, then the webhook is
  marked failing and the owner is emailed.
- Each delivery is signed so that the receiver can check it came from Ledgerly.

## Accounting exports

- Invoices and payments can be exported in a format that accounting software
  imports, from Settings → Export → Accounting. The export is a CSV file per
  month.
