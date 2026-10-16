# Customers and Bill History Design

**Status:** Approved for implementation planning

## Purpose

Give shopkeepers two read-only workspaces for answering the daily questions:

- Who currently owes the store money?
- Which bills created that credit?
- What was sold on a particular bill, to whom, and how was it settled?

Customers and Bills share one Bill Details destination. The backend remains
authoritative; Flutter may retain data only as a short-lived performance cache.

## Confirmed workflow

```text
Home -> Customers -> Customer details -> Bill details
Home -> Bills -------------------------> Bill details
```

### Customers

The default view is a searchable list of customer cards. Each card shows:

- customer name;
- phone number as secondary text;
- total outstanding credit as the primary amount;
- overdue state, when applicable;
- last purchase date;
- number of outstanding credit bills.

Customers can be searched by name or phone number, filtered by `All`, `Has
credit`, or `Overdue`, and sorted by highest credit, recent purchase, newest
customer, or name. Highest credit is the default sort.

Opening a customer shows identity, total outstanding credit, overdue and
upcoming credit summaries, and that customer's newest-first bill history.

### Bills

The Bills workspace lists bills newest first. Each card shows bill number,
date/time, total, status, payment method, customer when present, and outstanding
amount for credit bills.

Users can search by exact bill number, customer name, or phone number; filter by
bill status and payment method; and select a date range. Filters must compose
without returning bills from another store.

### Bill details

Bill Details is one reusable read-only page. It shows:

- bill number, status, creation/completion time, and optional display name;
- customer name and phone when present;
- settlement method and status;
- credit due date and note when present;
- every historical line using its bill-line snapshots;
- total due, cash tendered and change when relevant.

Historical product names, selling options, quantities and prices come from the
bill-line snapshot. The page must not resolve current product data to render an
old bill.

## Backend contract

All endpoints require `billing.read` and the active `X-Store-ID` tenant context.

### `GET /api/v1/customers`

Query parameters:

| Parameter | Values | Default |
| --- | --- | --- |
| `q` | customer-name text or phone digits | omitted |
| `credit_state` | `all`, `has_credit`, `overdue` | `all` |
| `sort` | `outstanding_desc`, `recent_purchase_desc`, `created_at_desc`, `name_asc` | `outstanding_desc` |
| `limit` | 1–100 | 50 |
| `cursor` | opaque cursor returned by the API | omitted |

Each item returns customer identity plus:

- `outstanding_credit_paise`;
- `outstanding_bill_count`;
- `overdue_credit_paise`;
- `overdue_bill_count`;
- `last_purchase_at`.

Credit totals count settlements whose method is `credit` and status is
`outstanding`. An entry is overdue only when its non-null `credit_due_date` is
earlier than the current date in `Asia/Kolkata`.

### `GET /api/v1/customers/{customer_id}`

Returns the same customer summary. Cross-store and missing IDs return the same
404 response so tenant existence cannot be inferred.

### Extended `GET /api/v1/bills`

Preserve existing parameters and add:

| Parameter | Meaning |
| --- | --- |
| `customer_id` | bills settled against one store customer |
| `method` | `cash`, `upi`, or `credit` |
| `settlement_status` | `paid` or `outstanding` |
| `q` | exact bill number, customer name, or customer phone |
| `date_from` / `date_to` | inclusive Asia/Kolkata calendar dates |

The existing newest-first `number_desc` cursor remains authoritative. Invalid
enum values, invalid dates, and `date_from > date_to` return validation errors.

## Product decisions and limits

- Customer creation remains part of checkout; this feature does not add a
  standalone create-customer form.
- This release is read-only. It does not edit customer identity, record credit
  repayments, partially settle credit, send WhatsApp messages, or export bills.
- The current schema has no repayment ledger. Therefore outstanding credit is
  the full `amount_due_paise` of every outstanding credit settlement. Repayment
  support requires a separate financial design and migration.
- Drafts, completed bills, and cancelled bills may appear in Bills. Customer
  histories naturally contain settled/completed bills because customer linkage
  currently belongs to settlement.
- Home remains a launcher and fetches no customer or bill data. `Customers` and
  `Bills` are permission-aware cards that push focused workspaces.
- No new permission is introduced; both cards require `billing.read`.

## Visual and interaction direction

- Use the established Ink Ledger theme and `WorkspacePage` shell.
- Cards are generous tap targets, but information hierarchy is amount-first,
  not illustration-first.
- Credit and overdue meaning must be communicated with text and icons, not color
  alone.
- Use skeleton rows during initial loading, inline retry on failure, an
  explanatory empty state, and bottom-triggered pagination.
- Search is debounced by 300 ms and changing any filter resets pagination.
- Support 360 x 640 phones and 200% text scale without clipped amounts or hidden
  actions.

## Verification requirements

- Strict store isolation for every query and aggregate.
- Stable pagination when aggregate values or timestamps tie.
- Correct Asia/Kolkata overdue and date-boundary behavior.
- No duplicate bills across pages.
- Shared Bill Details produces identical output from Customers and Bills.
- Customer and bill filters reset correctly on store change.
- Android Back returns Bill Details to the originating list and then Home.

