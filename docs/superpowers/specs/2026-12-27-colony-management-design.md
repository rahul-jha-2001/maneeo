# Maneeo Colony: design (2026-12-27)

> **Changed later: the base is flat, relation, person.** There is no builder any more. A person
> (`users`) exists from the day they are added and is linked to flats by `flat_users` (owner,
> tenant, family, maid, cook, driver…) and to a society by `society_roles` (main admin, manager,
> accountant, block secretary, worker, guard). Code asks for permissions, listed per role in
> `src/properties/access.py`. An operator adds a society with its first main admin. Where the
> text below speaks of builders, `memberships`, `occupancies` or `daily_help`, this note wins.

Status: approved 2026-12-27. Being built on branch `feature/colony`; section 12 shows how far it is.
Database structure: [2026-12-27-colony-management-schema.sql](2026-12-27-colony-management-schema.sql) (50 tables, loaded and checked on Postgres 17).

Points marked **(my call)** were not discussed and can be changed.

## 1. Why

Societies near Rahul, including his own, run on notebooks and phone calls:

- Gate entries at night go into a notebook. They are hard to audit, and nobody knows how truthful they are.
- Residents call the office again and again to learn the status of a service request.
- The office keeps its own records in notebooks.
- Paying maintenance is a hassle.
- Each block has its own WhatsApp group without the office in it, so news and problems travel slowly.

The customer is a **builder** with several properties, whose own staff run each society's office. The product is proven in Rahul's society first, then sold to the builder.

**Pitch:** see what is happening in every property, without notebooks.

### The pilot has worked when

- Every night entry for two weeks is in the app and the notebook is no longer used.
- Residents can see a request's status without calling the office.
- The office can answer "who came to flat B-203 on Tuesday night?" in under a minute.

### Goals

- One phone app for residents, guards, workers and office staff. A person's role decides what they see.
- One admin website for the office and the builder.
- Every property's data is kept apart from every other property's.
- Android and iPhone from the same code.

### Not in the first version

Amenity booking, polls, SOS button, guard patrol checkpoints, staff attendance, vendor contracts, parking allotment, meter readings, document library, full accounting (balance sheet, bank matching), calling through the app, and several builders managing one society.

### It has failed, even if it works, when

- Guards find it slower than the notebook and go back to writing.
- It shows ads or shares residents' data.
- Maintenance money passes through a Maneeo bank account.
- We tell the builder that entries are "guaranteed true". The app makes false or missing entries easier to spot; it cannot prevent them.

## 2. Approaches considered

| | Trade-off |
|---|---|
| **A. One app, screens by role (chosen)** | One thing to build and demo. The gate phone must be locked down carefully. |
| B. Separate resident and work apps | Simpler gate app, but two apps to release and support. |
| C. A website that works like an app | Fastest demo and works on iPhone, but weak at ringing alerts and offline gate entries. |

Rahul chose A on 2026-12-27, with React Native so that iPhone builds and updates are easy, and with code kept separate from the Flutter store app. Only the look is shared.

## 3. How it fits together

```
 Phone app (React Native)          Admin website (React)
 resident · guard · worker         office · builder
            \                         /
             ▼                       ▼
        colony.maneeo.shop  (existing nginx)
          /api/*  → colony-api (FastAPI)
          /*      → admin website (static files)
                      │
     ┌────────────────┼──────────────────┬──────────────────┐
     ▼                ▼                  ▼                  ▼
 Postgres        Cloud Storage      Firebase           Payment gateway
 schema "colony" (private photos)   login + push       (builder's own account)
```

```
colony/
├── backend/    FastAPI, same layout and tools as pharma/backend
├── app/        React Native + Expo (Android and iPhone)
├── admin/      React website
└── shared/     TypeScript used by both: API types, form rules, colours, wording
```

| Decision | Choice and reason |
|---|---|
| Backend | FastAPI, async SQLAlchemy and Alembic, like the other two backends. No imports from `store/` or `pharma/`. |
| Database | A `colony` schema in the existing Supabase database, with its own migration history. |
| Login | Phone OTP through Firebase. |
| **Separate Firebase projects for Colony, one live and one test (my call)** | Deleting a Colony account must not delete someone's Maneeo Store login. The shared test server key is also read-only and cannot send push notifications, which the gate pilot needs. |
| App libraries **(my call)** | Expo Router, TanStack Query, `expo-sqlite` for the offline gate, i18next for English and Hindi. |
| Shared types | Generated from the backend's OpenAPI description, so app, website and backend cannot drift apart. |
| Photos | A private Cloud Storage bucket. Links expire after 10 minutes. Images are re-encoded, which removes location data. |
| Background work | A `jobs` table and a loop inside the API process. No extra queue software. |

**Server memory:** production is one small VM. Before the first deploy, measure its free memory with the current services running. If a third backend does not fit with room to spare, move to the next VM size.

## 4. People and access

There are three kinds of link between a person and a property. One person can have several.

| Link | Table | Who |
|---|---|---|
| Builder | `organization_members` | `owner` (manages properties and people), `viewer` (reads the dashboard) |
| Works for or runs the property | `memberships` | `admin`, `manager`, `treasurer`, `secretary` (of one block), `worker`, `guard` |
| Owns or lives in a flat | `occupancies` | `owner`, `tenant`, `family` |

A person is added by phone number. The link becomes active when they first log in with that number. Nobody can join a flat by themselves.

| | Builder owner | Admin | Manager | Treasurer | Secretary | Worker | Guard | Resident |
|---|---|---|---|---|---|---|---|---|
| All-property dashboard | ✓ (viewer too) | | | | | | | |
| Flats, people, roles | ✓ | ✓ | flats and residents | | | | | own family |
| Gate register | ✓ | ✓ | ✓ | | | | current shift and people inside | own flat |
| Add gate entry | | | | | | | ✓ | |
| Approve visitors | | | | | | | | own flat, if they live there |
| Service requests | ✓ | ✓ | ✓ | | own block, view | assigned to them | | own flat and common area |
| Notices | ✓ | ✓ | ✓ | | own block | read | read | read |
| Bills and payments | view | ✓ | | ✓ | | | | own flat, if allowed |
| Moderate chat | ✓ | ✓ | ✓ | | own block | | | |

Rules:

- The backend checks access on every request. Hiding a button is only for convenience.
- When someone's access is missing, the API answers "not found", so it does not reveal that a record exists.
- An owner who rents out the flat sees bills and requests, but does not approve visitors.
- When a tenant moves out, access ends that day. The new tenant cannot see the previous tenant's visitors, requests or chats.
- Every change to roles, flats, bills or access is written to `audit_events`.

## 5. Modules

Each backend module has the same parts: `models.py` (tables), `schemas.py` (request and response shapes), `service.py` (rules), `router.py` (API).

| Module | Does | Tables |
|---|---|---|
| `identity` | Login, profile, account deletion | `users` |
| `properties` | Builders, societies, blocks, flats, roles, residents, vehicles, Excel import, handover | `organizations`, `organization_members`, `societies`, `society_counters`, `blocks`, `flats`, `memberships`, `occupancies`, `vehicles` |
| `gate` | Gate phones, shifts, visitors, approvals, register | `gates`, `gate_devices`, `guard_shifts`, `visitor_passes`, `daily_help`, `daily_help_flats`, `gate_visits`, `gate_visit_flats`, `gate_events`, `gate_corrections` |
| `requests` | Service requests and worker jobs | `service_categories`, `worker_categories`, `service_requests`, `service_request_events`, `service_request_files` |
| `notices` | Official announcements and who read them | `notices`, `notice_blocks`, `notice_files`, `notice_reads` |
| `chat` | Groups, messages, moderation | `chat_channels`, `chat_members`, `chat_messages`, `chat_reports`, `user_blocks` |
| `billing` | Charges, monthly bills, expenses | `charge_heads`, `flat_charges`, `bill_runs`, `bills`, `bill_lines`, `payments`, `expenses`, `billing_settings` |
| `payments` (not built yet) | Online payments through a gateway | `payment_accounts`, `payment_orders`, `payment_webhooks` |
| `notifications` | Push and in-app inbox | `push_devices`, `notifications` |
| `files` | Photo upload and private links | `files` |
| `dashboard` | Numbers for the office and builder | reads the others |
| `shared` | Settings, database, errors, logging, audit, jobs, retention | `jobs`, `audit_events` |

### 5.1 Properties

- The office uploads an Excel file: block, flat, floor, area, owner name and phone, tenant name and phone.
- The import shows every problem row first and saves nothing until the office confirms.
- **Handover:** a builder owner names the residents' committee's first admin and confirms. In one step the committee admin becomes active, the builder's access ends, the builder's office roles are removed, and the builder's payment account is switched off. The records stay with the society.

### 5.2 Gate

**Setting up.** An admin registers the shared gate phone once with a QR code. Guards do not need their own phone number. A guard taps their name and enters a 6-digit PIN to start a shift. Five wrong PINs lock that guard for 15 minutes.

**Visitor without a pass**

```
Guard: type, flat, name, photo  ──►  every resident who can approve is alerted
                                       │
     ┌───────────────┬─────────────────┴───────────┐
  Approve          Refuse                 No answer in 60 seconds
     │               │                             │
 Guard lets      Guard turns               Guard calls the resident,
 them in         them away                 records what they said
     │                                             │
 "Entered" ... "Left"              resident later sees "Was this your visitor?"
```

- The first answer counts. Later taps show who already answered.
- With no answer and no phone approval, the visitor is not let in.
- **Guest pass:** a resident shares a 6-digit code. The guard enters it and the resident is told the guest arrived.
- **Daily help:** a maid or driver has a 4-digit code and photo. The flats they work for are told they arrived.
- **Delivery to several flats:** one entry, with a separate answer from each flat.

**What makes the register auditable**

| Rule | What it catches |
|---|---|
| Events cannot be edited or deleted. The database refuses it. | Rewriting history |
| Mistakes are fixed by adding a correction with a reason. The original stays visible. | Quiet changes |
| Phone time and server time are both kept | Entries written up later |
| Each gate phone numbers its events 1, 2, 3… and gaps are shown | Entries that never reached the server |
| Every event names the guard's shift | "It wasn't me" |
| Residents can mark an entry "not my visitor" | Invented approvals |
| The register highlights offline entries, phone approvals, unverified shifts and visitors still inside | Where to look first |

It cannot catch a visitor the guard never enters. Someone with direct access to the database could also remove these protections, so that access stays limited to the operator.

**When the internet is down**

- The gate phone keeps flats, daily help and valid passes, and saves entries on the phone.
- Residents cannot be alerted, so the guard phones them and records the answer.
- Entries upload in order when the connection returns. Sending one twice has no effect.
- A shift started offline is marked "PIN not verified", because PINs are never stored on the phone.
- A pass used offline is checked again on upload. If it was already used up, the entry stays and is highlighted.

**Privacy**

- Names, phone numbers, vehicle numbers, companies and photos are removed after 90 days (each society can choose 7 to 365). Values in corrections are removed too.
- The event itself stays: time, flat, guard and outcome.
- Guards see residents' names and flats. A resident's number appears only when the guard taps "Call", and each such look-up is recorded.

### 5.3 Service requests

```
queued ──► assigned ──► visited ──► done ──► closed
              │            │  ▲       │
              └──► waiting ◄──┘       └──► reopened (back to queued)
                (part, resident, vendor or approval)
```

- A resident picks a category, writes the problem and adds photos.
- The office assigns a worker. The worker updates the status from their phone.
- "Waiting" must say what for, with an expected date where known, for example "Waiting for a part, expected Friday".
- The resident sees the whole timeline and gets a notification for each change.
- After "done", the resident confirms or reopens it. With no reply it closes after 3 days.
- Each category has a target time. Overdue requests go to the top of the office's list.
- A queued request can be cancelled by the person who raised it. After that only the office can cancel.
- Office notes can be marked internal, and residents never see those.

### 5.4 Notices and chat

**Notices** are official and one-way. The office picks the whole society or certain blocks, and sees who has not read them.

**Chat groups are created automatically:** whole society, one per block, secretaries, and staff. Who is in a group is worked out from flats and roles each time, so nobody manages lists by hand and someone who moves out is out at once. New residents see only what was said since they moved in. Custom groups can come later **(my call)**.

- **Office staff are in every block group, and shown as members.** This is what is missing from today's WhatsApp groups. The app tells residents this before they first post.
- Anyone can turn a message into a service request with one tap. The group then sees its number.
- Moderators can remove a message, silence a person for a time, or let only moderators post.
- People can report messages and block a person, which app stores require for apps with chat.
- **Delivery (my call):** while a chat is open the app asks for new messages every 5 seconds; otherwise a push notification arrives. Live connections can replace this later without changing the stored data.
- There are no private one-to-one chats in the first version **(my call)**, to avoid harassment problems.

### 5.5 Maintenance and payments

- **Charges** can be a fixed amount per flat, a rate per square foot, or apply to chosen flats. A flat can have its own amount.
- **Monthly run:** the office previews all bills, fixes anything odd, then publishes. Publishing twice for the same month is refused.
- **Late fee:** a fixed amount, added once to the next bill for each overdue bill.
- **Old dues** from the notebook are entered as an opening balance.
- **Mistakes:** a published bill is never edited. It is cancelled with a reason and issued again. A payment entered wrongly is reversed, not deleted.
- **Paying:** the resident taps Pay and uses UPI. The office can also record cash, cheques and bank transfers. Every payment gets a numbered receipt.
- A payment settles the oldest bill first. Anything extra stays as credit for the next bill.

**What a flat owes** = its issued bills − its payments that were not reversed. It is always calculated, never stored, so it cannot disagree with the records.

**What is built so far (my calls)**

- Bills, office payments and expenses are built. Online payment waits for a gateway account. Until then the resident sees the society's own "how to pay" text (UPI ID, bank details), and the office records what arrives.
- Which bill a payment settled is worked out each time, oldest first, so there is no `payment_allocations` table to keep in step.
- Publishing needs the total the office saw in the preview. If anything changed since, it is refused and the office looks again.
- A late fee is charged once per unpaid monthly bill, never on old notebook dues.
- A cash entry needs no reference. UPI, bank transfer and cheque entries need the UTR or cheque number.
- The admin and treasurer change money records. The builder's owner can only look. A manager sees none.
- GST has no columns yet; they are added when a CA has confirmed the calculation.

**Money safety**

- Money goes directly to the builder's or society's own gateway account. Maneeo never holds it.
- A payment counts only after the gateway confirms it to our server. The app saying "success" is not enough.
- Repeated gateway messages are ignored. Missed ones are found by checking unfinished payments every 15 minutes.
- If the amount received differs from the amount asked, the payment is held for the office to check.
- Gateway keys are stored encrypted, and the key that opens them is kept outside the database.

**GST** is off by default. When switched on, a society sets its rate, and tax is added for a flat whose charges for the month go over ₹7,500. Published sources disagree on the details, so a CA must confirm the calculation before any society turns it on.

### 5.6 Notifications

| Event | Who | How strong |
|---|---|---|
| Visitor waiting | Residents of the flat who can approve | Loudest the phone allows, with Approve and Refuse |
| Request update | Person who raised it, assigned worker | Normal |
| Urgent notice | Selected blocks | Loud |
| Notice, new bill, receipt | Selected residents | Normal |
| Chat message | Group members who have not muted it | Normal, grouped |

The change and its notification job are saved together, so a crash cannot lose the alert. Visitor alerts are sent at once, and retried if sending fails. They expire when the visitor is answered.

## 6. Screens

The app opens on the right home for the person's role. Someone with several roles or flats gets a switcher at the top.

```
RESIDENT HOME              GATE PHONE                 WORKER JOBS
┌─────────────────────┐    ┌─────────────────────┐    ┌─────────────────────┐
│ Green Park · B-203 ▾│    │ Main Gate   Ramesh  │    │ My jobs (3)         │
│                     │    │ ┌───────┐ ┌───────┐ │    │                     │
│ ● Visitor waiting   │    │ │ Guest │ │Delivery│ │    │ #142  B-203         │
│   Amit · Guest      │    │ └───────┘ └───────┘ │    │ Kitchen tap leaking │
│ [Approve] [Refuse]  │    │ ┌───────┐ ┌───────┐ │    │ Due today           │
│                     │    │ │  Cab  │ │ Code  │ │    │ [I have visited]    │
│ Maintenance ₹3,000  │    │ └───────┘ └───────┘ │    │ [Waiting for part]  │
│ Due 10 Jan   [Pay]  │    │ Waiting (1)         │    │ [Done]              │
│                     │    │ B-203 Amit    0:24  │    │                     │
│ Request #142        │    │ Inside (6)          │    │ #139  Lift, Block A │
│ Waiting for part    │    │ A-101 Swiggy [Left] │    │ Overdue 1 day       │
├─────────────────────┤    │                     │    │                     │
│Home Gate Help Chat Me│   │ ● Online  [End shift]│   │                     │
└─────────────────────┘    └─────────────────────┘    └─────────────────────┘
```

| Phone app | Screens |
|---|---|
| Everyone | Login, choose property, notices, chat, notifications, profile, language, delete account |
| Resident | Home, visitor alert, my visitors, create pass, daily help, my requests, raise request, dues and receipts, family |
| Guard | Start shift, new entry, waiting, people inside, enter code, this shift's entries |
| Worker | My jobs, job details |
| Office | Requests to assign, register, post a notice. Everything else is on the website. |

| Admin website | Screens |
|---|---|
| Builder | All properties, one property, people, add property, handover |
| Office | Today, flats and residents, Excel import, gate register, request board, notices, chat reports, staff and roles, settings |
| Money | Charges, monthly run, dues list, record payment, expenses, Excel export |

**Shared components:** button, status chip, flat picker, person row, photo picker, timeline, money amount, empty state, offline banner, confirm dialog. The website adds a data table, filter bar and import review.

**Look:** the Maneeo style already in use.

- Colours: ivory `#F7F3E9`, green `#246B45`, pale green `#DCEBDF`, turmeric `#D8892B`, charcoal `#242722`.
- Fonts: Baloo 2 for headings, Mukta for text. Both support Hindi.
- The gate screens use extra-large buttons and few words, and a dark version for night **(my call)**.
- Status is always written out, never shown by colour alone.

## 7. Database

The SQL file is the full reference. These diagrams show the main links.

**People and flats**

```mermaid
erDiagram
  organizations ||--o{ societies : manages
  organizations ||--o{ organization_members : has
  societies ||--o{ blocks : has
  blocks ||--o{ flats : has
  flats ||--o{ occupancies : "owned or lived in"
  flats ||--o{ vehicles : has
  societies ||--o{ memberships : "staffed by"
  users ||--o{ organization_members : is
  users ||--o{ memberships : is
  users ||--o{ occupancies : is
```

**Gate**

```mermaid
erDiagram
  gates ||--o{ gate_devices : has
  gate_devices ||--o{ guard_shifts : "used in"
  memberships ||--o{ guard_shifts : works
  gates ||--o{ gate_visits : records
  gate_visits ||--|{ gate_visit_flats : "asks"
  flats ||--o{ gate_visit_flats : answers
  gate_visits ||--|{ gate_events : "permanent history"
  gate_visits ||--o{ gate_corrections : "corrected by"
  visitor_passes |o--o{ gate_visits : "used for"
  daily_help |o--o{ gate_visits : "arrives as"
```

**Service requests, notices and chat**

```mermaid
erDiagram
  service_categories ||--o{ service_requests : groups
  flats |o--o{ service_requests : "raised for"
  memberships |o--o{ service_requests : "assigned to"
  service_requests ||--|{ service_request_events : timeline
  service_request_events ||--o{ service_request_files : photos
  notices ||--o{ notice_blocks : "sent to"
  notices ||--o{ notice_reads : "read by"
  chat_channels ||--o{ chat_members : has
  chat_channels ||--o{ chat_messages : has
  service_requests |o--o{ chat_messages : "created from"
```

**Money**

```mermaid
erDiagram
  charge_heads ||--o{ flat_charges : "special rate"
  bill_runs ||--o{ bills : creates
  flats ||--o{ bills : owes
  bills ||--|{ bill_lines : has
  flats ||--o{ payments : makes
  payment_accounts ||--o{ payment_orders : "receives (later)"
  payment_orders ||--o| payments : "becomes (later)"
```

**Rules the database enforces itself:**

- A record in one society cannot point to a flat, person or bill in another.
- Money is whole paise, and a bill's total must match its parts.
- Gate, request and audit histories cannot be changed or deleted.
- A gate phone cannot send the same event number twice.
- Only one billing run per month, one open shift per gate phone, and one payment per gateway order.

Loading the SQL also checked twelve of these behaviours, including blocked edits, blocked cross-society links, and removing personal details after the retention period.

## 8. Main data shapes

What the app gets after login, which decides the screens it shows:

```ts
type Me = {
  user: { id: string; name: string; phone: string; language: "en" | "hi" };
  organizations: { id: string; name: string; role: "owner" | "viewer" }[];
  societies: {
    id: string;
    name: string;
    roles: { role: StaffRole; blockId?: string }[];
    flats: {
      id: string; label: string;              // "B-203"
      relation: "owner" | "tenant" | "family";
      approvesVisitors: boolean; seesBills: boolean;
    }[];
  }[];
};
type StaffRole = "admin" | "manager" | "treasurer" | "secretary" | "worker" | "guard";
```

What a gate phone sends, online or later. The server answers for each event separately:

```ts
type GateSync = { events: GateEvent[] };
type GateEvent = {
  id: string;                 // made on the phone
  deviceSeq: number;          // 1, 2, 3…
  shiftId: string;
  visitId: string;
  kind: "arrived" | "approved" | "refused" | "no_response" | "entered" | "left";
  occurredAt: string;         // phone time
  flatId?: string;
  decidedVia?: "phone_call" | "pass" | "daily_help";
  visit?: {                   // only with "arrived"
    kind: "guest" | "delivery" | "cab" | "service" | "daily_help";
    flatIds: string[]; name?: string; phone?: string; vehicle?: string;
    company?: string; partySize: number;
    passId?: string; dailyHelpId?: string; offline: boolean;
  };
};
type GateSyncResult = { results: { id: string; status: "saved" | "already_saved" | "rejected"; code?: string }[] };
```

A service request as a resident sees it:

```ts
type ServiceRequest = {
  id: string; number: number; title: string; category: string;
  place: string;              // "B-203" or "Lift, Block A"
  status: "queued" | "assigned" | "visited" | "waiting" | "done" | "closed" | "cancelled";
  waitingFor?: "part" | "resident" | "vendor" | "approval";
  expectedOn?: string; dueAt: string;
  worker?: { name: string };
  timeline: { at: string; by: string; text: string; photos: string[] }[];
  version: number;
};
```

A flat's dues:

```ts
type Dues = {
  flat: string; totalDuePaise: number; creditPaise: number;
  bills: { number: number; period: string; dueOn: string; totalPaise: number; paidPaise: number }[];
  payments: { receiptNumber: number; receivedOn: string; method: string; amountPaise: number }[];
};
```

Errors use the same shape as the pharmacy API: `{ "error": { "code", "message", "details" } }`.

## 9. API

All paths start with `/api`. `{s}` is the society id.

| Area | Main calls |
|---|---|
| Login | `POST /auth/session`, `GET /me`, `PATCH /me`, `DELETE /me`, `PUT /me/push-devices/{id}` |
| Builder | `GET /organizations/{o}/dashboard`, `POST /organizations/{o}/societies`, `/organizations/{o}/members`, `POST /societies/{s}/handover` |
| Property | `/societies/{s}/blocks`, `/flats`, `/occupancies`, `/memberships`, `/vehicles`, `POST /imports/preview`, `POST /imports/confirm` |
| Gate phone (its own token) | `POST /gate/enrol`, `POST /gate/shifts`, `POST /gate/shifts/{id}/end`, `GET /gate/data`, `POST /gate/sync`, `POST /gate/photos`, `POST /gate/call-number` |
| Gate, resident | `POST /societies/{s}/visits/{id}/decision`, `POST …/visits/{id}/check`, `/societies/{s}/passes`, `/daily-help` |
| Gate, office | `GET /societies/{s}/register`, `POST …/visits/{id}/corrections`, `GET …/register/export` |
| Requests | `/societies/{s}/requests`, `POST …/{id}/assign`, `/status`, `/comments`, `/reopen`, `/rating` |
| Notices | `/societies/{s}/notices`, `POST …/{id}/read`, `GET …/{id}/unread` |
| Chat | `GET /societies/{s}/channels`, `GET /channels/{c}/messages?after=`, `POST /channels/{c}/messages`, `POST /messages/{id}/report`, `/remove`, `/to-request`, `PUT /channels/{c}/members/{u}` |
| Billing | Under `/societies/{s}/billing`: `/charges`, `/settings`, `POST /months/preview`, `POST /months`, `GET /dues`, `GET /flats/{f}`, `POST /bills/{id}/cancel`, `/payments`, `POST /payments/{id}/reverse`, `/expenses` |
| Online payments (later) | `POST /societies/{s}/flats/{f}/pay`, `POST /webhooks/payments/{accountId}` |
| Files | `POST /societies/{s}/files`, `GET /files/{id}/link` |

- The phone creates the id for anything it might send twice (visits, requests, messages, payments), so a retry never makes a duplicate.
- Request updates send the `version` they saw. If someone else changed it first, the app shows the latest and asks again.

## 10. Privacy and safety

- The main duties under India's data protection rules are reported to start on 13 May 2027. Get legal advice before selling, including on who is responsible for the data: builder, society or Maneeo.
- Collect only what a feature uses. No ads, and no selling or sharing of data.
- Account deletion removes the name, phone and login. Bills, gate events and request history stay with the flat, without personal details.
- Logs never contain phone numbers, codes, PINs or tokens.
- Login, codes, PINs and look-ups are rate limited.
- A lost gate phone can be switched off from the website at once.
- The nightly database backup must include the `colony` schema. Restoring it must be tested before the pilot.

## 11. Testing

- **Access:** for every API call, someone from another society and someone with the wrong role must be refused.
- **Gate:** sending twice, out of order, long offline periods, two residents answering together, used-up passes, number gaps.
- **Money:** rounding, part payments, extra payments, late fees, reversals, repeated and missed gateway messages.
- **Real phones:** visitor alerts on a cheap Android phone in battery-saving mode and on an iPhone, locked and on silent.
- **With a guard:** time a real guard against the notebook. The target is under 20 seconds for a delivery **(my call)**.

## 12. Build order

Each step gets its own plan and ends with something usable.

| Step | What | Ends with | Code on 2026-12-27 |
|---|---|---|---|
| 0 | **Alert test:** a tiny throwaway app that rings on locked Android phones and an iPhone | Knowing whether app approval is good enough, and what the phones allow | Not done: needs real phones |
| 1 | Backend, app and website set-up, login, flats, people, roles, Excel import | The society's flats are loaded | Built; real phone login needs a Firebase project |
| 2 | Gate | The night register is in the app | Built |
| 3 | Service requests and worker jobs | **Pilot starts; first demo to the builder** | Built |
| 4 | Notices and chat | Block groups move over | Built |
| 5 | Maintenance and payments | A month is billed and paid | Bills and office payments built; online payment waits for a gateway account |
| 6 | Builder dashboard, handover, iPhone release | **Ready to sell** | Dashboard and handover built; no iPhone build yet |

Step 0 comes first because ringing alerts are the riskiest part. Android limits full-screen alerts to certain kinds of apps, and iPhones do not let ordinary apps ring like a call. If alerts are not reliable, the guard's phone call becomes the main route, and that changes the gate screens.

## 13. Open questions

None of these stop steps 0 to 4.

1. **Who pays the gateway fee?** The pharmacy research estimated about 2% plus GST, roughly ₹71 on ₹3,000. The design supports either the society absorbing it or adding it to the payment. Whether it may be added depends on the gateway's and UPI's rules, which must be checked.
2. **Which gateway account will the builder use:** one per property, or one for all? The design assumes each property can have its own.
3. **Product name.** "Maneeo Colony" is a working name.
4. **What will the builder pay?** Not needed to build, but needed before the pitch.
5. **Permission for the pilot.** The office must agree before real residents' data is loaded.
