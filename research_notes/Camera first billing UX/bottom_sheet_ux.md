# Camera-first billing drawer UX

## Should the bill use a collapsed and expanded bottom drawer?

### Takeaway
Yes. A persistent two-detent drawer is a strong fit for camera-first billing: the collapsed state preserves scanning space while continuously exposing bill identity, item count and total; the expanded state supports review and editing. It should be implemented as a **standard/persistent sheet**, not a dismissible modal, because the bill is core workspace state and must never disappear.

### Cited Findings
- Android Material 3 exposes a standard `BottomSheetScaffold` with an explicit collapsed `sheetPeekHeight`, a persistent sheet state, a drag handle and optional swipe behavior. This directly supports a camera surface with a persistent cart peek above it. — [Android Developers: BottomSheetScaffold](https://developer.android.com/reference/kotlin/androidx/compose/material3/BottomSheetScaffold.composable)
- Android's partial-sheet guidance supports a sheet that initially occupies part of the screen and can then expand to full screen. — [Android Developers: Partial bottom sheet](https://developer.android.com/develop/ui/compose/components/bottom-sheets-partial)
- Apple describes resizable sheets as resting at specific detents, recommends a grabber to communicate resizability, and says the grabber can be tapped to cycle between detents and operated with VoiceOver. Although this is iOS guidance, the discoverability principle transfers well to Android. — [Apple HIG: Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets)
- Flutter's `DraggableScrollableSheet` coordinates sheet resizing with its inner scrolling content and supports explicit snapping between chosen sizes. — [Flutter API: DraggableScrollableSheet](https://api.flutter.dev/flutter/widgets/DraggableScrollableSheet-class.html); [Flutter API: snap](https://api.flutter.dev/flutter/widgets/DraggableScrollableSheet/snap.html)
- Material's Android `BottomSheetBehavior` models stable collapsed, half-expanded and expanded states, and can prevent the sheet from being hidden. — [Android Developers: BottomSheetBehavior](https://developer.android.com/reference/com/google/android/material/bottomsheet/BottomSheetBehavior)

### Inferences
- Use exactly two stable application states: `collapsed` and `expanded`. Do not allow an arbitrary resting height; it makes the scanner/cart boundary unpredictable during repeated checkout work.
- The collapsed sheet must never be draggable off-screen. It is the cashier's durable proof of which bill is active and what has been scanned.
- The collapsed peek should contain meaningful content, not merely a handle: `Bill #24`, `3 items`, `₹420`, the last-added item, plus an explicit `Review bill` label/action. That makes the feature understandable before the user discovers dragging.
- Use a visually small handle but a large tappable header. An upward/downward chevron can reinforce state, but it must not be the only explanation or the only target.
- Expanded state should pause barcode analysis immediately; collapsing should resume it only after the closing transition completes and no other sheet/dialog is active. This prevents unintended scans while the cashier is changing quantities or removing lines.
- A slight camera scrim can appear during the transition, but the fully expanded bill should become an opaque Ink Ledger surface so text and controls do not compete with moving imagery.

### Gaps
- The official sources do not provide POS-specific studies comparing a full-screen camera plus cart drawer against a split camera/cart layout. The recommendation is an application of platform sheet guidance to this workflow and still needs device observation with shopkeepers.

## How should discoverability, gestures, back behavior and nested scrolling work?

### Takeaway
Dragging can be a convenient accelerator, but tapping must be the primary guaranteed path. The complete collapsed header should expand the bill, the expanded header should collapse it, and Android Back should collapse the bill before navigating away. The inner cart should scroll only after the sheet reaches its expanded detent.

### Cited Findings
- WCAG 2.2 requires functionality that uses dragging to have a single-pointer alternative that does not require dragging. — [W3C WAI: Dragging Movements](https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements)
- Android accessibility guidance says not to rely on gestures for all actions and to provide accessibility actions that support every flow. — [Android Developers: Accessibility foundations](https://developer.android.com/design/ui/mobile/guides/foundations/accessibility)
- Apple's accessibility guidance similarly recommends simple gestures and onscreen alternatives to gestures, including a button when swipe dismissal is available. — [Apple HIG: Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- Material's `BottomSheetDragHandleView` becomes clickable with an accessibility service and toggles between supported sheet states, demonstrating that the handle requires an explicit semantic action rather than remaining decorative. — [Android Developers: BottomSheetDragHandleView](https://developer.android.com/reference/com/google/android/material/bottomsheet/BottomSheetDragHandleView)
- Android recommends touch targets of at least 48 by 48 dp and descriptions that explain each control's purpose. — [Android Developers: Make apps more accessible](https://developer.android.com/guide/topics/ui/accessibility/views/apps-views)
- Android's bottom-sheet behavior supports coordination with nested scrolling children and allows sheet dragging from nested content to be controlled. — [Android Developers: BottomSheetBehavior](https://developer.android.com/reference/com/google/android/material/bottomsheet/BottomSheetBehavior.html)
- Flutter's draggable sheet resizes until it reaches its limit, then scrolls the builder's child when that child uses the supplied `ScrollController`. — [Flutter API: DraggableScrollableSheet](https://api.flutter.dev/flutter/widgets/DraggableScrollableSheet-class.html)
- Android Back represents backward navigation and supports custom UI-state handling through system back callbacks; predictive Back is intended to preview the destination and reduce unexpected outcomes. — [Android Developers: Custom back navigation](https://developer.android.com/guide/navigation/navigation-custom-back); [Android Developers: Predictive back](https://developer.android.com/guide/navigation/custom-back/predictive-back-gesture)

### Inferences
- Make the entire peek header at least 64–80 dp tall and tappable. Give it the semantic label `Review bill, 3 items, total ₹420` and action hint `Double tap to expand`. The small chevron should be part of this one combined target, not an adjacent tiny button.
- In expanded state, change the semantic action to `Collapse bill and resume scanner`. Visually show a down chevron plus text such as `Back to scanning` on first use or whenever discoverability testing shows ambiguity.
- Allow vertical dragging from the handle/header region. Tapping anywhere in the header should deterministically move to the other detent.
- Use snap behavior with only the collapsed and expanded extents. Velocity may choose the direction, but release should never leave the drawer stranded halfway.
- When expanded, upward gestures first finish expanding the sheet; after expansion, the cart list scrolls. A downward gesture collapses the drawer only when the cart is already scrolled to its top. This avoids fighting between line-item scrolling and sheet movement.
- Android system Back order should be: close an open child dialog/quantity sheet; otherwise collapse the expanded bill; otherwise leave Billing. The first Back must not discard or cancel the bill.
- Do not treat collapse as dismissal. The bill remains active and intact, the total remains visible, and scanner resumption is a UI state transition rather than navigation.
- Keep the drawer drag region away from Android's bottom gesture inset and pad its bottom actions above the navigation area.

### Gaps
- Official sources do not specify an ideal collapsed height for a mobile POS drawer. It must be tested on the smallest supported phone with the app's actual bill summary and system gesture insets.
- Platform guidance does not establish whether users understand a chevron better than a grabber in this specific context. A brief moderated test should compare `handle + chevron + Review bill` against the handle alone; the evidence strongly disfavors the arrow alone.

## How should accessibility, keyboard, large text, screen readers and reduced motion behave?

### Takeaway
The drawer must remain fully operable without dragging, announce its state and bill updates without flooding TalkBack, reflow at 200% text, and switch to near-instant state changes when reduced motion is requested. Any keyboard-driven input should expand the bill and keep the focused field and checkout action visible above the IME.

### Cited Findings
- Android 14 supports font scaling up to 200% and directs developers to test at the maximum setting; it also warns against fixed-height assumptions and recommends scaled pixels for text and line height. — [Android Developers: Android 14 accessibility](https://developer.android.com/about/versions/14/features#accessibility)
- WCAG requires text to resize to 200% without loss of content or functionality and identifies clipping, truncation and obscuring controls as failures. — [W3C WAI: Resize Text](https://www.w3.org/WAI/WCAG21/Understanding/resize-text)
- WCAG reflow guidance calls for content to remain usable in a narrow, single-direction scrolling layout and warns that fixed/sticky surfaces can obscure focused content. — [W3C WAI: Reflow](https://www.w3.org/WAI/WCAG22/Understanding/reflow.html)
- Android requires custom window-like components such as bottom sheets to expose a descriptive, unique pane title so accessibility services can announce pane changes meaningfully. — [Android Developers: Accessibility semantics](https://developer.android.com/develop/ui/compose/accessibility/semantics); [Android Developers: Accessibility principles](https://developer.android.com/guide/topics/ui/accessibility/principles)
- Android recommends `Polite` live regions for important nonurgent changes and warns against live regions on frequently updating content because they can overwhelm users. — [Android Developers: Accessibility semantics](https://developer.android.com/develop/ui/compose/accessibility/semantics)
- WCAG 2.2 sets a 24 by 24 CSS-pixel minimum target at Level AA, while Android's native recommendation is the more generous 48 by 48 dp; larger targets are especially helpful for frequently used or hard-to-undo actions. — [W3C WAI: What's new in WCAG 2.2](https://www.w3.org/WAI/standards-guidelines/wcag/new-in-22/); [Android Developers: API accessibility defaults](https://developer.android.com/develop/ui/compose/accessibility/api-defaults)
- Android's edge-to-edge keyboard guidance says apps must handle system window insets including the onscreen keyboard. — [Android Developers: Software keyboard](https://developer.android.com/develop/ui/views/layout/sw-keyboard)
- Material's bottom-sheet behavior can automatically expand when an offscreen child requests focus, specifically to reveal keyboard- or accessibility-focused content. — [Android Developers: BottomSheetBehavior](https://developer.android.com/reference/com/google/android/material/bottomsheet/BottomSheetBehavior)
- Apple recommends minimizing timed auto-dismissed UI and using explicit actions because some people need longer to process or navigate with assistive technology. — [Apple HIG: Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)

### Inferences
- Give the expanded drawer a unique pane announcement such as `Bill review, Bill 24`. Move screen-reader focus to its heading when it opens; restore focus to the collapsed `Review bill` control when it closes.
- The drawer control needs explicit button semantics, expanded/collapsed state, and separate accessibility actions for `Expand bill` and `Collapse bill`. Do not expose the decorative handle and chevron as duplicate focus targets.
- Scanned-item feedback should be a polite, debounced announcement such as `Dettol Soap added, bill total ₹420`. Do not announce every camera detection frame or repeatedly announce the same barcode.
- At 200% text, let the collapsed peek grow vertically or simplify to two rows; never truncate the total, item count, or `Review bill` action. The expanded cart becomes a single vertical scroll surface, with checkout controls remaining reachable rather than pinned over focused content.
- Opening manual search, quantity entry, customer phone or tendered amount should force the drawer to the expanded detent before showing the keyboard. Apply IME/system insets so the focused field and primary action stay above the keyboard; return to expanded review after the keyboard closes rather than unexpectedly resuming scanning.
- When TalkBack or another accessibility service is active, scanning should not depend on visually aligning a barcode alone. Preserve manual search and clearly announce scan success/failure.
- Respect reduced-motion preferences by replacing springy dragging/settling effects with a short fade or immediate jump between detents. Preserve the state change and focus transition; animation must not be necessary to understand what happened.
- Scanner pause state should also be exposed semantically (`Scanner paused while reviewing bill`) and changed to `Scanner ready` after collapse. Avoid timed disappearance for information essential to completing the bill.

### Gaps
- Android's public design guidance found here does not prescribe exact reduced-motion timing for a two-detent sheet. The safest implementation is to eliminate nonessential movement when the system preference requests reduced motion and verify it on physical Android devices.
- The sources do not define optimal TalkBack wording for a POS scanner. The proposed announcements require testing for repetition, latency and clarity in the actual scan loop.
