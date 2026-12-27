# Maneeo Colony pilot: implementation plan

> For agentic workers: implement ONE task from this file. Your dispatch names it.

**Goal:** a society can load its flats, run its gate register and handle service requests.
**Spec:** `docs/superpowers/specs/2026-12-27-colony-management-design.md` (steps 1 to 3 of section 12).
**Out of scope now:** chat, notices, billing, payments, handover, builder dashboard, deployment.

## How it is split

The foundation (already on `feature/colony`) fixes everything the parts share: database models, the
first migration, access rules, job and notification helpers, and **every endpoint's path, request
and response shape** as stubs that raise `NotImplementedError`. Each task fills in one area on its
own branch, so tasks run in parallel without touching each other's files.

| Task | Owns (may edit) |
|---|---|
| 1 Properties | `colony/backend/src/properties/` except `models.py` and `access.py`; `src/admin/`; `tests/test_properties*.py`, `tests/test_import*.py`, `tests/test_admin*.py` |
| 2 Gate | `src/gate/` except `models.py`; `tests/test_gate*.py` |
| 3 Requests | `src/requests/` except `models.py`; `tests/test_requests*.py` |
| 4 Platform | `src/files/`, `src/notifications/`, `src/shared/jobs.py`, `src/shared/runner.py`, the lifespan in `src/main.py`; `tests/test_files*.py`, `tests/test_notifications*.py`, `tests/test_jobs*.py` |
| 5 Admin website | `colony/admin/` |
| 6 Phone app | `colony/app/` |

## Global constraints

- Do not change models, migrations, schemas (`schemas.py`), route signatures, `access.py` or
  `tests/world.py`. If one is wrong or missing something, work around it and say so in your report.
- Data of another society answers 404, never 403. Look rows up by `society_id` AND `id`.
- Errors use `src/shared/errors.py` with a short snake_case code. Never `HTTPException`.
- Times are UTC in the database. Anything about a "day" uses the society's `timezone`.
- Never log or audit phone numbers, codes, PINs or tokens.
- Row locks (`with_for_update`) wherever two people can act on the same record.
- Unique-constraint clashes become a 409 with a clear code, not a 500.
- No N+1 queries in list endpoints.
- Code is typed (mypy strict), short, and split into small files: `router.py` only wires, rules live
  in `service.py` or named files beside it. No comments that repeat the code.
- Tests go through the HTTP API with `make_world`, are named for the behaviour they prove, and
  include: another society's admin (404), a wrong role (403), and every rule in your task.
- All words people read are plain and short. Apps have English and Hindi.

## Task 1: Properties

- Builder routes: owner may do everything; viewer may only list societies. Others get 404.
- `create_society` also creates the counters rows (`request`, `bill`, `receipt`), one gate named
  "Main Gate" and these service categories with target hours: Plumbing 24, Electrical 24,
  Carpentry 72, Cleaning 24, Lift 12, Security 12, Other 48.
- Flat labels are `{block}-{number}`. Flats sort by block order, then number naturally (2 before 10).
- Resident adding family: only an owner or tenant with `lives_here`, only `relation="family"`, only
  that flat; `sees_bills` is forced to false. 403 otherwise.
- `add_occupancy` for a phone that already has an account activates it at once and links the user;
  otherwise it is `invited`. Same for memberships and organization members.
- `lives_here=false` forces `approves_visitors=false`.
- Ending an occupancy stops access at once. A resident may end only family they could have added.
- Memberships: secretary needs a block; guard needs a PIN and becomes `active` without an account;
  others need a phone. PINs are hashed with argon2 (`pwdlib`). Setting a PIN clears lockout.
- The last active admin of a society with no builder organization cannot be removed (409 last_admin).
- Vehicle numbers are stored upper case without spaces or dashes.
- Import columns: Block, Flat, Floor, Area (sq ft), Owner name, Owner phone, Tenant name, Tenant
  phone. Accept `.xlsx` up to 2 MB and 5,000 rows; read-only mode; numbers typed as numbers in Excel
  (101.0) become "101". Problems to report: missing block or flat, repeated flat in the sheet, bad
  phone, name without phone and the reverse, bad area or floor, wrong headings, not an Excel file.
  Existing flats are updated, not duplicated; people already on a flat are not invited twice. With a
  tenant, the owner is added with `lives_here=false`. Add `openpyxl` (and `types-openpyxl` for dev).
- Export-style cells never start a formula: prefix text beginning with = + - @ with a quote.
- `python -m src.admin.cli create-organization --name N --owner-phone P` creates a builder and
  invites its first owner. It writes an audit event and prints the id.
- Every change writes `record_audit` with field names and ids only.

## Task 2: Gate

- Enrolment: the code is 32 random url-safe characters, stored hashed, valid 15 minutes, used once.
  The token is 43 random characters, stored hashed.
- Shifts: right PIN gives `pin_verified=true`. No PIN gives `pin_verified=false`. Five wrong PINs in
  a row lock the guard for 15 minutes (429 pin_locked). The failure count is saved even though the
  request fails. Sending the same shift id again returns the saved shift. An open shift on that
  phone is ended when the next one starts.
- Sync: events are handled in order, each in its own savepoint. Same id again gives `already_saved`.
  Reject codes: `sequence_reused`, `unknown_shift` (not this phone's), `unknown_visit`,
  `unknown_flat`, `missing_field`, `not_allowed_now`, `invalid_pass`, `unknown_daily_help`.
  An event from this phone that is out of time order is still saved.
- `arrived`: creates the visit and one `gate_visit_flats` row per flat. A usable pass approves it
  (`pass`), counts one entry and finishes the pass at its maximum. Daily help approves it for the
  flats they work for (`daily_help`). Otherwise it is `waiting`, and the flat's approvers get an
  urgent notification with link `{"screen":"visit","society_id":…,"id":…}`.
- An offline event with a pass that is expired, cancelled or used up is still saved, with the flag
  `pass_problem`. An online one is rejected with `invalid_pass`.
- Offline visits are not announced as waiting. Residents are told afterwards: "Was this your visitor?"
- Status: any flat approved makes the visit `approved`; all refused makes it `refused`. `entered` needs
  at least one approval, else `not_allowed_now`. `left` needs `inside`.
- `decide_visit`: approver of that flat only (403), only while that flat is `pending` or
  `no_response` and the visit has not ended. The row is locked; the second person gets 409
  `already_answered`. Repeating your own same answer returns 200.
- `check_visit`: only for a `phone_call` decision, by someone who lives in the flat. A dispute
  notifies `office_user_ids`.
- Residents see a visit only if it arrived on or after their `starts_on`, and only their own flats' rows.
- Pass codes: 6 random digits, unique among the society's active passes, retried on a clash. A pass
  whose `valid_until` has passed shows as `expired`; its code can be reused (mark it finished).
- Daily help codes: 4 random digits, unique among active. Arrival tells the flats' residents.
- `get_call_number` needs an open shift on this phone and a visit to that flat that is `waiting`;
  writes an audit event.
- Register flags are computed in SQL so `flagged=true` pages correctly. Corrections never change the
  visit; the detail shows both. A correction to `left_at` must be an ISO time with offset, after entry.
- Gaps: missing `device_seq` numbers per phone, using `lag()`, including numbers before the first.
- CSV export: UTF-8 with BOM, local times, formula-safe cells, audited.
- Retention: `@periodic("gate_retention", every_seconds=3600)` clears visitor name, phone, vehicle,
  company, photo (via `delete_files`) and correction values older than the society's
  `gate_retention_days`, sets `purged_at` and writes a `purged` event, 500 visits at a time.
- Put rules in small files: `sync.py`, `visits.py`, `register.py`, `passes.py`, `daily_help.py`,
  `devices.py`, `retention.py`.

## Task 3: Requests

- Numbers come from `society_counters` (`request`), locked, starting at 1. Create the row if missing.
- Create: same id by the same person returns the saved request; same id by anyone else is 409
  `id_taken`. A resident may use only their own flats or a common area; staff without a flat
  (worker, secretary) may raise common-area requests. The office may use any flat. The category must
  be active. `due_at` = now + target hours; urgent halves it.
- Who may change status:
  - assigned worker or office: assigned→visited, waiting, done; visited→waiting, done;
    waiting→visited, waiting (new reason), done
  - office: any open status → cancelled; done→closed
  - person who raised it, or anyone active in that flat: queued→cancelled (raiser only); done→closed
- Assign: office, from queued, assigned, visited or waiting, to an active worker. Moving a visited or
  waiting request to a different worker sets it back to assigned.
- Reopen: raiser, that flat's people or office, from done or closed, within 14 days of `done_at`.
  Back to queued, worker cleared, new due time, `reopened_count` + 1.
- Rate: raiser only, when closed; can be changed.
- `version` goes up on every change; an old one gives 409 `request_changed`.
- `allowed` in the detail is worked out by the SAME functions that enforce the rules.
- Internal comments and their photos are visible to the office and assigned worker only.
- Secretaries see their block's requests, read-only plus normal comments.
- A new tenant must not see requests from before their `starts_on`, unless they raised them.
- Notifications (link `{"screen":"request","society_id":…,"id":…}`): created → office; assigned →
  worker and raiser; status → raiser; reopened → office; comment → raiser, worker and office except
  the author, and never the raiser for an internal comment.
- `@periodic("close_done_requests", every_seconds=900)` closes requests done longer than the
  society's `request_auto_close_days`, with a system event.
- Lists sort newest first; `office` and `jobs` views put overdue first only through the `overdue`
  filter, so paging stays simple.

## Task 4: Platform

- Files: size limit from settings, checked while reading; type decided by content; at most 40
  megapixels; re-encoded to JPEG, longest side 1600, quality 85, no metadata. Storage key
  `{society_id}/{purpose}/{uuid}.jpg`.
- Storage protocol with `LocalStorage` (`FILES_LOCAL_DIR`, links signed with HMAC and an expiry,
  constant-time comparison, no path escape) and `GcsStorage` (V4 signed links, 10 minutes; on a VM
  without a key file, sign through the IAM API). GCS is used when `FILES_BUCKET` is set. Blocking
  calls run in a thread. Settings must refuse the default `LINK_SIGNING_KEY` in production.
- `delete_files` marks rows deleted and queues a `delete_stored_file` job.
- Notifications inbox routes: only my own; paging by `created_at`.
- Push job: sends to all the user's phones through FCM with the notification's title, body and
  string-only data (`notification_id`, `kind`, link fields). Urgent: Android high priority, channel
  `visitors`, 60 second expiry; iOS `time-sensitive`, priority 10. Normal: channel `general`.
  Removes tokens FCM reports as unregistered. Skips an urgent push older than 2 minutes. Sender
  behind a protocol with a fake for tests, like `store/backend/src/devices/push.py`.
- Runner: started in the app's lifespan when `RUN_BACKGROUND_JOBS`. Claims due jobs with
  `FOR UPDATE SKIP LOCKED` and `locked_until`, runs each in its own session, retries after
  10 s × 2^attempts (at most 1 hour), gives up after 8 attempts with `last_error` (error type only).
  Polls every second and is woken at once after a commit that queued a job in this process.
  Periodic handlers run under a Postgres advisory lock. Finished jobs older than 7 days are deleted.
  A failing handler never stops the loop. Shutdown waits up to 10 seconds. Handler modules are
  imported so they register. Tests must not start it by themselves.

## Task 5: Admin website

- Vite, React, TypeScript strict, TanStack Router and Query, react-hook-form with zod, i18next.
  Types from `colony/shared/api.d.ts` through `openapi-fetch`; colours from `colony/shared/theme.ts`.
- Phone OTP login with Firebase web SDK; config from `VITE_FIREBASE_*`. With `VITE_DEV_LOGIN=1` in a
  dev build only, a phone number alone logs in with `fake-token:<digits>:<phone>`.
- Property switcher. Pages: Today (request counts, gate numbers, items needing attention), Requests
  (board and list, detail with timeline, assign, status), Gate register (filters, flags explained in
  words, detail with events and corrections, gaps, CSV export), Flats (list, detail, people,
  vehicles, end stay), Import (download template, upload, review problems, confirm), Staff (add,
  remove, PIN, worker skills), Daily help, Gate phones (QR code, revoke), Settings (society,
  categories). Builder: properties list, add property, members.
- Show actions from `allowed` and roles; handle loading, empty, error and "changed by someone else".
- Works at 360 px wide and by keyboard. Status is always written out.
- Tests with Vitest and Testing Library for: API client errors, role-based menu, import review,
  assign flow, register flags. `npm run check` runs types, lint and tests together.

## Task 6: Phone app

- Expo (current stable SDK), TypeScript strict, Expo Router, TanStack Query, `expo-sqlite`,
  `expo-secure-store`, `expo-camera`, i18next (English, Hindi). Types and colours from
  `colony/shared`. Bundle id `shop.maneeo.colony`. Android and iPhone.
- Login through a small `AuthProvider` interface: Firebase phone OTP (`@react-native-firebase/auth`)
  and a dev login (`fake-token:<digits>:<phone>`) that exists only when `__DEV__` and
  `EXPO_PUBLIC_DEV_LOGIN=1`. Without Firebase config files the project must still type-check and test.
- Resident: home, visitor alert with Approve and Refuse, my visitors, "Was this your visitor?",
  guest passes with share, daily help, my requests, raise with photos, request detail with timeline
  and actions from `allowed`, family, notifications inbox, profile, language, delete account.
- Worker: my jobs, job detail, status with reason and photos. Office: requests to assign, register
  (read), today's numbers. A person with several roles or flats gets a switcher.
- Gate mode: scan the enrolment QR; the phone then opens only gate screens. Start shift with PIN,
  new entry (kind, flat search, details, photo), waiting list with a 60 second countdown (server
  value), call resident and record the answer, code entry for passes and daily help, inside list
  with Left, end shift. Large buttons, few words, dark theme.
- Offline gate: SQLite outbox. Event, sequence number and local state are saved in one transaction
  BEFORE the screen changes. Upload in order, one at a time, in batches of 100; `saved` and
  `already_saved` leave the outbox; `rejected` goes to a visible list, never silently dropped.
  Continue the sequence from the larger of the local value and `last_device_seq`. Polls visits
  every 3 seconds while anyone is waiting, else every 20 seconds. Banner shows offline and unsent count.
- Notifications: register the FCM token after login, remove it on logout, open the right screen from
  a push. Android channel `visitors` with maximum importance. Ringing like a phone call is NOT part
  of this task; it needs the device test in step 0.
- Tests with Jest for the outbox (order, retry, crash between steps, sequence after reinstall),
  visit state, role-based home, and countdown. `npm run check` runs types, lint and tests together.

## Review focus

1. Two residents answer the same visitor at the same moment: exactly one answer is kept.
2. A gate phone uploads a night of entries twice after a bad connection: no duplicates, no loss.
3. A tenant moved out yesterday: every route refuses them, and the next tenant sees nothing of theirs.
4. An office user of society A uses ids from society B in every body field, not only the path.
5. Excel files typed by hand: numbers as text, spaces, blank rows, repeated flats, +91 and 0 phones.

## After the tasks

Merge each branch into `feature/colony` after review, run every check together, try the whole flow
against a local server, then review the full branch. No push and no deploy without Rahul's go-ahead.
