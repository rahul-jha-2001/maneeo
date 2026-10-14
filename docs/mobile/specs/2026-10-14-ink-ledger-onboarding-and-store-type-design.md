# Ink Ledger Onboarding and Store Type Design

**Status:** Approved direction; ready for phased implementation planning  
**Date:** 2026-10-14  
**Surface mode:** Operate  
**Audience:** Indian small-shop owners and staff on affordable Android phones  
**Visual authority:** `unknown/.impeccable/mocks/ink-ledger-welcome-v1.png`

## Outcome

Move a new user from installation to a real store workspace with the least ceremony possible. The onboarding should establish trust, verify the user's phone, collect a usable display name, and either create or join a store. It is not a product tour.

The first-value moment is reaching Home with a real store selected. Inventory and billing education belongs in their own first-use empty states, not in account setup.

## Product Principles

1. Show the welcome screen only once per installation. A returning signed-out user begins at phone entry.
2. Preserve the existing backend-driven session state machine. Onboarding renders those states; it must not duplicate them in a separate wizard state.
3. Ask only for information needed now: phone number, SMS code, display name, and—only for an owner—store name and store type.
4. Joining staff never choose or change the store type.
5. Store type personalizes future defaults; it does not enable, disable, or authorize product behavior.
6. Every screen must remain usable at 360×640 logical pixels, with the keyboard open, and at 200% text scaling.
7. Illustration yields to function: shrink it and then remove it before controls overflow or leave the visible keyboard-safe area.

## Ink Ledger Visual System

| Token | Value | Use |
|---|---:|---|
| Canvas | `#F7F5F1` | App and onboarding background |
| Surface | `#FFFFFF` | Forms, sheets and primary cards |
| Raised surface | `#F0EDE7` | Selected options and quiet containers |
| Ink | `#20242A` | Primary text |
| Muted ink | `#555B63` | Supporting copy |
| Action navy | `#2457A7` | Primary actions, focus and links |
| Action container | `#D9E5FF` | Selected card fill and quiet emphasis |
| Ledger copper | `#8B4F32` | Rare illustration and brand detail only |

Success, warning and error colors remain semantic and must not borrow copper or navy merely for decoration. Shadows are restrained; separation comes from surface tone, one-pixel outlines and spacing.

## Illustration Direction

Use one owned, local illustration family:

- geometric storefronts, counters, receipt-paper folds and barcode lines;
- predominantly ink/navy with one restrained copper detail;
- warm-stone negative space and no gradients;
- rounded geometry without cartoon faces or mascot styling;
- no text baked into illustration assets;
- provide meaningful semantics only when the art communicates information; otherwise exclude it from accessibility traversal.

Assets:

| Screen | Asset concept | Priority |
|---|---|---|
| Welcome | A complete small-shop counter with scanner, receipt and stocked shelves | Hero |
| Phone | Phone beside a short printed receipt | Compact |
| Profile | Ledger identity card/name badge | Compact |
| Store choice | One storefront splitting into owner and staff paths | Medium |
| Create store | Blank storefront fascia receiving a name | Compact |
| Join store | Six-character token passed toward a storefront | Compact |
| Pending approval | Request slip resting at the owner's counter | Medium |

Rich illustrations may ship as optimized PNGs, matching the app's existing home-art pipeline. The logo/mark should be a code-native or vector-safe shape so the native splash remains crisp and Android 12 compatible.

## End-to-End Flow

```mermaid
flowchart TD
    A[Native splash] --> B{Welcome seen on this install?}
    B -- No --> C[Welcome]
    B -- Yes --> D[Mobile number]
    C --> D
    D --> E[Six-digit OTP]
    E --> F{Display name exists?}
    F -- No --> G[Your name]
    F -- Yes --> H{Store state}
    G --> H
    H -- No membership or request --> I[Choose Create or Join]
    I -- Create --> J[Store name and type]
    I -- Join --> K[Six-character join code]
    K --> L[Pending owner approval]
    H -- Pending request --> L
    H -- One membership --> M[Home]
    H -- Multiple memberships --> N[Choose store]
    J --> M
    L -- Approved on refresh/resume --> M
    N --> M
```

The welcome preference is local convenience, never authentication or business state. Failure to read it should safely show Welcome; failure to write it must not block phone authentication.

## Screen Contract

### Native Splash

- Warm-stone background, centered Ink Ledger mark, no spinner and no marketing copy.
- Remain visible only until Flutter paints the first useful frame.
- Do not keep it open while waiting for the network bootstrap.

### Welcome

- Headline: **Your shop, organised.**
- Supporting copy: **Inventory, billing and your daily shop work in one place.**
- Benefit row: **Bill faster · Know your stock · Manage your team**
- Primary action: **Set up my store**
- Secondary action: **I already have an account**
- Both actions mark Welcome as seen and continue to phone entry. The distinction is orientation, not separate authentication behavior.

### Mobile Number

- Heading: **Enter your mobile number**
- Fixed `+91` prefix and a ten-digit numeric field.
- Supporting copy: **We'll send a verification code by SMS.**
- Primary action: **Send code**
- Reject empty, non-numeric and non-ten-digit input locally before Firebase is called.
- Use the existing Firebase verification flow and expose provider failures in a calm inline error container.

### OTP

- Heading: **Enter the 6-digit code**
- Show a masked destination number and provide **Change number**.
- Retain one semantic text input visually represented by six boxes; support paste and `AutofillHints.oneTimeCode`.
- Submit automatically only when all six digits exist, while keeping **Verify and continue** as an explicit accessible action.
- Resend uses the Firebase resend token and a visible countdown; it cannot be repeatedly tapped while cooling down.

### Display Name

- Heading: **What should we call you?**
- Supporting copy: **This name will be visible to your store owner and team.**
- One name field and **Continue**.
- Trim whitespace; require 1–100 characters after trimming.

### Store Path

Replace the segmented control with two large, independently understandable cards:

- **Create my store** — **I own or manage this shop.**
- **Join a store** — **I work at an existing shop.**

The choice navigates to a focused form. Switching paths must not silently submit or destroy typed values during the same session.

### Create Store

- Heading: **Tell us about your store**
- Field: store name; helper: **This name appears in the app and on bills.**
- Field: store type shown as a large selector row.
- Primary action: **Create store**
- Show no success interstitial. A successful create and bootstrap enters Home.

Store type choices use stable API codes:

| API value | Visible label |
|---|---|
| `kirana_grocery` | Kirana / Grocery |
| `pharmacy` | Pharmacy |
| `stationery` | Stationery |
| `hardware` | Hardware |
| `clothing` | Clothing |
| `electronics_mobile` | Electronics / Mobile |
| `food_beverage` | Food & Beverage |
| `general_retail` | Other retail |

The store-type selector opens a modal bottom sheet containing single-select cards or radio rows. It is required for new stores. Existing stores migrate to `general_retail`. Store type must not affect permissions, available units, products, billing, inventory calculations or barcode behavior.

### Join Store

- Heading: **Enter your store code**
- One six-character alphanumeric code input with automatic uppercase normalization.
- Supporting copy: **Ask the store owner for their six-character code.**
- Notice: **The owner must approve your request.**
- Primary action: **Request access**

### Pending Approval

- Heading: **Waiting for owner approval**
- Show store name and request time.
- Primary action: **Check again**
- Secondary action: **Join another store**
- Tertiary action: **Create my own store**
- Refresh on app foreground and explicit action. Avoid continuous animation and aggressive polling.

### Store Selection

- Heading: **Choose a store**
- Order last-selected store first, then remaining active memberships.
- Each row shows store name, role badge and chevron.
- Keep illustration small or omit it; this is an operational selection screen.

## Store Data Contract

`stores.store_type` is a non-null, validated string with the eight allowed values above. API responses expose it as `store_type` in:

- store creation response;
- current-store detail;
- authentication bootstrap membership summaries.

The create-store request requires it. The backend remains the authority and rejects unknown values with HTTP 422. Idempotency hashing naturally includes it because it is part of the request body.

Editing store type belongs in Store Settings and is explicitly outside this onboarding implementation. The initial migration and APIs must not invent settings UI or a mutable endpoint.

## Component Strategy

Prefer framework primitives over new presentation packages:

| Need | Decision |
|---|---|
| Fields, buttons, cards, sheet, radios | Flutter Material 3 |
| Session-state transition | `AnimatedSwitcher` with reduced-motion fallback |
| OTP | Retain and harden existing six-box component |
| Welcome-seen preference | `shared_preferences` using its async API |
| Native splash | `flutter_native_splash` as build tooling |
| Rich illustration | Local optimized PNGs |
| Swipe tutorial/PageView | Do not use |
| Lottie/Rive | Do not add |
| Third-party OTP field | Do not add |

## Responsive and Accessibility Rules

- Minimum interactive target: 48×48 logical pixels.
- Body copy must meet 4.5:1 contrast; large text must meet 3:1.
- Every form keeps its primary action reachable above the keyboard through scrolling and bottom safe-area padding.
- At 200% text scale, option cards stack vertically and illustrations collapse.
- Loading buttons preserve their width and label semantics.
- Focus order follows visual order; decorative art is excluded from semantics.
- Do not communicate errors or selection through color alone.
- Respect platform reduced-motion settings; transitions become immediate or short fades.

## Failure and Recovery

- Welcome preference failure: continue safely and never block authentication.
- SMS send failure: keep the number and allow retry.
- OTP failure: keep the OTP screen, clear only the invalid code, and preserve change-number access.
- Bootstrap failure after authentication: show Retry and Sign out without restarting Firebase verification.
- Create-store network uncertainty: retain the same idempotency key for the identical name/type payload.
- Invalid store type from stale clients: return 422; Flutter maps it to an inline store-type error.
- Pending approval: retain the request and refresh without creating duplicates.

## Explicit Non-Goals

- Product or billing tutorials during account setup.
- Store-type-specific business rules.
- Editable store type or store-settings redesign.
- Language selection and full localization in this phase.
- Animated illustration runtime.
- Cloud deployment work.

## Acceptance Criteria

1. A first-install owner can reach Home through welcome → phone → OTP → name → create store with name and type.
2. A returning signed-out user begins at phone entry without seeing Welcome again.
3. A staff member can request access without seeing or choosing store type.
4. Existing stores bootstrap as `general_retail` after migration.
5. Store type appears in create, current-store and bootstrap responses and survives idempotent retries.
6. All onboarding screens work at 360×640, keyboard open and 200% text scale without overflow.
7. Existing session, authorization and store-isolation behavior remains unchanged.
