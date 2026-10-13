# Home and Workspace Navigation Design

**Status:** Proposed; visual direction approved

**Approved visual reference:**
[`home-page-approved-v1.png`](../assets/home/home-page-approved-v1.png)

## Purpose

Replace the persistent bottom navigation with a permission-aware Home screen
that launches focused Billing, Inventory, and Staff workspaces. Home is a task
launcher, not a dashboard.

This change must make the app easier to understand without weakening active
bills, store isolation, role-based access, or Android back behavior.

## Product decisions

- Home contains no sales figures, stock counts, charts, alerts, or other live
  business data.
- The entire workspace card is one navigation target. Cards do not contain
  nested actions.
- Billing owns bill creation, active-bill recovery, and bill switching. Home
  exposes only `Open billing` through the Billing card.
- Home has no bottom navigation bar or floating action button.
- The header is store-first and contains no personal greeting.
- Workspace availability follows the active membership's permissions.

## Information architecture

### Header

The safe-area-aware header contains:

- active store name as the primary title;
- the current membership's combined role label;
- a 48 dp circular profile control with a dropdown indicator.

The profile control opens an account menu containing:

- the signed-in user's display name and phone number as non-editable identity
  context;
- `Switch store` only when multiple memberships are available;
- `Sign out`.

Editing profile information is not introduced by this feature.

### Workspace cards

The card order is stable:

1. **Billing** — `Scan items and create a bill`
2. **Inventory** — `Products and stock`
3. **Staff** — `Manage store access`

Billing is a full-width hero card. Inventory and Staff use equal secondary
cards when both are available. Each card has a task-specific illustration and
a restrained navigation affordance.

Permissions determine visibility:

| Card | Required permission |
| --- | --- |
| Billing | `billing.read` |
| Inventory | `inventory.read` |
| Staff | `store.users.manage` |

The layout reflows instead of leaving a blank slot when a card is unavailable.
If only one workspace is permitted, its card remains a generous full-width
target. If no workspace is permitted, Home shows a clear access-empty state
with account and sign-out access preserved.

## Navigation behavior

- A card tap pushes its workspace as a full-screen route.
- Android system Back and the workspace app-bar Back action return to Home.
- Back from Home exits/backgrounds the app normally.
- The bottom `NavigationBar`, selected-index state, and previous-tab behavior
  are removed.
- Billing no longer relies on the app shell's tab-switch callback. Any
  cross-workspace shortcuts must return through Home unless separately
  specified later.
- Store switching closes workspace routes, reboots the session for the selected
  store, and returns to that store's Home.
- Permission loss while a workspace is open returns the user to the refreshed
  permission-aware Home rather than leaving an inaccessible page visible.

## Startup and resume behavior

- A fresh authenticated session and a completed store switch open Home.
- Moving the running app between foreground and background preserves the
  current route, including Billing.
- Entering Billing records that Billing is the recoverable workspace.
- Explicitly returning from Billing to Home clears that recovery marker.
- If Android kills the process while Billing is open, the next authenticated
  launch restores Billing and its active draft context.
- Inventory and Staff do not restore directly after process death; they reopen
  through Home.
- If Billing permission or the selected store is no longer valid during
  restoration, recovery fails closed to Home or store selection.

The marker is local navigation state only. Bills and business data remain
backend-authoritative.

## Visual direction

The approved composition uses:

- an off-white background with generous spacing;
- deep forest-green type and primary emphasis;
- a muted mint Billing card;
- a warm pale-amber Inventory card;
- a quiet lavender Staff card;
- large, polished retail illustrations;
- bold card titles and concise supporting copy;
- rounded Material surfaces without nested cards or heavy shadows.

The reference image is a composition contract, not a screen bitmap to embed in
the app. Billing, Inventory, and Staff illustrations must be exported as
separate reusable assets with transparent backgrounds and prompt provenance.
Text, cards, role labels, chevrons, and the profile control remain native
Flutter widgets.

## Responsive and accessibility behavior

- Every interactive target is at least 48 x 48 dp.
- The page respects Android status/navigation insets.
- Home scrolls on short screens.
- At narrow widths or large text scales, Inventory and Staff stack vertically.
- At 200% text scale, card text remains readable, illustrations yield space,
  and every available card remains reachable without overflow.
- Cards expose button semantics using their visible title and supporting copy.
- Role and permission state are communicated by text, not color alone.
- Focus order is header/profile, Billing, Inventory, then Staff.
- Motion is limited to the standard Material route transition and pressed
  feedback; there is no decorative entrance sequence.

## Flutter structure

The implementation should separate shell navigation from Home presentation:

- `AppShell` owns session/store changes, route restoration, and workspace
  navigation.
- `HomePage` renders the permission-filtered launcher.
- `HomeWorkspaceCard` renders one accessible card variant.
- `AccountMenu` renders identity context, store switching, and sign out.
- A small local navigation-state adapter stores and clears Billing recovery.

Home must not fetch product, bill, stock, customer, or analytics data.

## Verification requirements

Automated coverage must verify:

- Home replaces the bottom navigation.
- Each permission combination exposes only allowed cards.
- Card taps open the correct workspace and Back returns Home.
- Billing restoration survives process-state reconstruction and fails closed
  when permission/store context changes.
- Store switching returns to the new store's Home.
- Account menu items appear under the correct conditions.
- No Home construction triggers business-data repository calls.
- Compact 360 x 640 layout and 200% text scale have no overflow.
- Existing Billing, Inventory, Staff, session, and store-switch tests remain
  green after the shell migration.

Device verification must cover normal font scale, 200% font scale, Android
Back, background/foreground Billing resume, process restart from Billing, and
store switching.

## Out of scope

- Dashboard metrics, summaries, alerts, or analytics
- Home search
- Notification center
- Profile editing
- New backend endpoints
- Redesigning the internals of Billing, Inventory, or Staff
- Changing authorization rules
