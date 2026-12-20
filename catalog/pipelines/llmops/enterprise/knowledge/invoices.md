# Invoices

## Creating invoices

- An invoice needs a client, at least one line item and a due date.
- Line items have a description, a quantity, a unit price and an optional tax
  rate. Up to 200 line items per invoice.
- Payment terms can be set per client: due on receipt, 15, 30, 45 or 60 days.
- Drafts are saved automatically every 10 seconds.

## Editing and voiding

- An invoice can be edited until it is sent. After that, it can only be
  voided and replaced by a new one, so that every sent invoice keeps its number.
- A voided invoice stays in the list, marked "Void", and is excluded from
  reports.
- A paid invoice cannot be voided. Issue a credit note instead.

## Credit notes

- A credit note reduces what a client owes. It can be linked to one invoice
  or kept as a credit on the client's account.
- Credit notes have their own number sequence, starting with "CN-".
- A credit on the account is applied automatically to the client's next
  invoice.

## Invoice numbers

- Invoice numbers are sequential per account and cannot be reused.
- The prefix (for example "INV-") and the next number can be changed in
  Settings → Invoices, but never to a number already used.

## Recurring invoices

- Recurring invoices are available on Pro and Team.
- They can repeat weekly, monthly, quarterly or yearly, and stop on a chosen
  date or after a number of occurrences.
- Each occurrence is created at 06:00 in the account's time zone and sent
  automatically, or kept as a draft if "review before sending" is on.

## Payment reminders

- Payment reminders are available on Pro and Team.
- They are sent 3 days before, on, and 7 days after the due date.
- Each reminder can be turned off per invoice.

## Late fees

- A late fee can be added automatically to overdue invoices: either a fixed
  amount or a percentage of the balance, up to 10 %.
- The late fee is added once, 1 day after the due date. It is never compounded.

## Currencies and languages

- Supported currencies: USD, CAD, EUR and GBP. One invoice has one currency.
- Exchange rates are not applied: an invoice is paid in the currency it shows.
- Invoices can be issued in English or French, chosen per client.

## Branding

- A logo (PNG or JPG, up to 2 MB) and an accent colour can be added to every
  invoice on Pro and Team.
- The "Sent with Ledgerly" footer is shown on Starter and removed on paid plans.
