# Color Systems for High-Frequency Retail Operations

## How should brand/action color differ from success, warning, error, information, selection, and scanner feedback?

### Takeaway
Give brand/action its own hue family and reserve it for interactivity and the single dominant task; keep transaction state colors semantically exclusive. Scanner feedback should reuse the success/warning/error/info families but have scanner-specific tokens and always pair color with a glyph, label, sound, or haptic cue.

### Cited Findings
- Material 3 assigns primary to the highest-emphasis actions and active states, secondary to less prominent controls, tertiary to smaller special-emphasis elements, and error to urgent error states. Each fill has a paired `on*` foreground; container roles are fills, not text/icon colors. — [Material Design 3: Color roles](https://m3.material.io/styles/color/the-color-system)
- Fluent separates alias tokens into neutral, brand, status, and generic groups. It supplies success, warning, and danger families as separate background, foreground, and border tokens in both light and dark schemes. — [Fluent 2: Color tokens](https://fluent2.microsoft.design/color-tokens/)
- Carbon distinguishes interactive color from support/status colors and provides low-contrast notification backgrounds for error, success, information, and warning (`red-10`, `green-10`, `blue-10`, `yellow-10` in its white theme). — [Carbon: Color tokens](https://www.carbondesignsystem.com/building-blocks/foundations/color/tokens)
- Apple advises against using the same color for different meanings: if brand color marks borderless buttons as interactive, using it on noninteractive text is confusing. It also says color should be used judiciously for brand, status, and feedback. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
- WCAG 2.2 says color must not be the only visual means of conveying information, actions, prompts, or distinctions; shape or text should provide the same meaning. — [W3C: Understanding Use of Color](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html)
- Required UI-component and graphical indicators need at least 3:1 contrast against adjacent colors; the W3C test explicitly includes each component state. — [W3C: Understanding Non-text Contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)

### Inferences
- Recommended semantic split for Flutter:

  | Role/token family | Operational meaning | Typical components | Do not use for |
  |---|---|---|---|
  | `actionPrimary`, `onActionPrimary`, `actionPrimaryContainer` | User can act / current active control | “Charge”, “Save stock”, scan trigger, active tab | Paid, in-stock, scan success |
  | `success`, `onSuccess`, `successContainer` | Completed, paid, reconciled, stock accepted | status chip, receipt banner, completed-row marker | Generic buttons or selection |
  | `warning`, `onWarning`, `warningContainer` | Attention/review; process may continue | low stock, duplicate scan, offline queue | Hard failure or destructive action |
  | `error`, `onError`, `errorContainer` | Failed, blocked, destructive, invalid | payment declined, invalid barcode, void/delete | Discounts, promotional emphasis |
  | `info`, `onInfo`, `infoContainer` | Neutral system/process information | syncing, scanner initializing, queued | Selected controls if blue is also brand |
  | `selection`, `onSelection`, `selectionOutline` | User-selected row/filter/value | selected SKU, tender, filter chip | Workflow outcome/status |
  | `scanActive` | Camera/scanner is listening | reticle, scan-region outline | Success confirmation |
  | `scanSuccess` | Item accepted | brief flash/ring plus check, tone/haptic | Permanent stock state |
  | `scanWarning` | Duplicate or review needed | amber flash plus “Already added” | Failed decode |
  | `scanError` | Rejected/unreadable/not found | red flash plus reason and retry | Mere delay |
- Treat scanner tokens as aliases of core semantics (`scanSuccess -> success`, etc.) so behavior can evolve independently without inventing more hues. `scanActive` can map to `info` or action color only while capture is active.
- Payment states should be labeled as well as colored: `Paid` + check; `Pending` + clock/spinner; `Declined` + error icon; `Refunded` + directional/refund icon. This meets the non-color requirement and improves glance recognition.
- Prefer a blue/indigo action family so green, amber/orange, and red remain unambiguous for success, warning, and failure. If the brand is green, choose a visibly distinct blue action family in the product UI or differentiate action vs success with fill, shape, icon, and wording rather than hue alone.

### Gaps
- The authoritative systems describe feedback/status semantics but do not publish a barcode-scanner-specific color taxonomy; the scanner aliases above are an application-level inference.
- No rigorous study located in this scoped search establishes that a particular hue improves barcode-scanning speed. Validation should measure task errors and scan-to-confirm time, not preference alone.

## What color dosage and neutral-surface strategy supports scanability in dense operational screens?

### Takeaway
Make neutrals carry the layout and reserve chroma for actions, selection, and exceptions. Dense POS and inventory screens need a small, stable surface hierarchy, high-contrast text and controls, and low-chroma status containers rather than large saturated panels.

### Cited Findings
- Material defines surfaces as backgrounds and large low-emphasis areas, supplies five surface-container levels for hierarchy, and recommends `onSurface`/`onSurfaceVariant` for text and icons. It distinguishes `outline` for important control boundaries from `outlineVariant` for decorative dividers. — [Material Design 3: Color roles](https://m3.material.io/styles/color/the-color-system)
- Carbon's role-based model separates background, layer, field, border, text, icon, support, and interactive tokens. In its light themes, layers alternate between white and gray 10; it explicitly advises avoiding midtones as primary backgrounds. — [Carbon: Color overview](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview)
- Fluent defines separate neutral backgrounds with rest, hover, pressed, and selected values, keeping interaction-state shifts inside the neutral system instead of recoloring every component with the brand hue. — [Fluent 2: Color tokens](https://fluent2.microsoft.design/color-tokens/)
- WCAG 2.2 requires 4.5:1 contrast for normal text and 3:1 for large text; essential component/state indicators and graphics require 3:1 against adjacent colors. — [WCAG 2.2](https://www.w3.org/TR/WCAG22/); [W3C: Understanding Non-text Contrast](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)
- Apple recommends testing color schemes across lighting conditions because colors appear darker and more muted in bright surroundings and brighter/more saturated in dark environments. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)

### Inferences
- A practical dosage target (design heuristic, not a sourced standard) is roughly 80–90% neutral pixels on routine screens. Let chroma appear mainly in the primary CTA, selection/focus, compact status markers, and transient scan/payment feedback. Full-width colored fills should be reserved for blocking or short-lived messages.
- Use three operational surface levels in most mobile flows, not all five available Material roles: `surfaceCanvas`, `surfaceSection`, and `surfaceRaised`. Add `surfaceInput` only if editable fields need stronger recognition. Too many subtly different grays increase decoding cost.
- Warm-neutral surfaces can feel familiar without corrupting semantics: light canvas `#F7F5F1`, section `#FFFFFF`, raised/input `#F0EDE7`; dark canvas `#111315`, section `#191C1F`, raised/input `#22262A`. These are proposed values and require contrast testing in the actual Flutter typography/component stack.
- Keep primary body text near-neutral (`textPrimary`), secondary metadata clearly lower emphasis (`textSecondary`), and disabled content separate from secondary content. Do not signal “disabled” only by low opacity if the result makes important labels unreadable.
- For long shifts and bright retail floors, provide a high-contrast mode or at least test sunlight/low-brightness conditions. Barcode IDs, price totals, quantity fields, tender selection, and destructive confirmations deserve stricter contrast than decorative metadata.

### Gaps
- No authoritative source gives a universal percentage for color dosage in POS or warehouse UIs; the 80–90% neutral recommendation is a synthesis heuristic that should be validated with representative screens.
- The cited guidance is cross-product rather than a controlled HCI comparison of colored versus neutral POS screens under real retail lighting.

## How should light and dark schemes be composed rather than mechanically inverted?

### Takeaway
Keep semantic token names and component mappings constant, but assign mode-specific values. Dark mode needs lighter foregrounds, stepped lighter layers above a dark base, less glaring content, and separately tuned status/accent ramps—not RGB inversion.

### Cited Findings
- Apple explicitly states that dark colors are not necessarily inversions of light counterparts. Dark Mode uses dimmer backgrounds and brighter foregrounds, with base backgrounds receding and elevated backgrounds becoming brighter. — [Apple HIG: Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)
- Carbon uses the same role tokens across themes while changing their values. Its light layers alternate white and gray 10; its dark layers become one step lighter with each added layer, and it warns against components darker than the dark background except in high-contrast mode. — [Carbon: Color overview](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview)
- Material provides `surfaceDim` and `surfaceBright` roles that preserve relative brightness behavior across themes, while ordinary surface/container tones adapt. It warns that fixed accent colors may create contrast problems and recommends adaptive primary/secondary/tertiary roles where contrast matters. — [Material Design 3: Color roles](https://m3.material.io/styles/color/the-color-system)
- Fluent's alias table maps the same semantic status token to different palette tones in light and dark—for example, success foreground uses a dark green shade in light mode and a light green tint in dark mode. — [Fluent 2: Color tokens](https://fluent2.microsoft.design/color-tokens/)
- Apple recommends semantic/adaptive colors and asks custom palettes to provide light, dark, and increased-contrast variants. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)

### Inferences
- Model Flutter colors as two complete `ThemeExtension` value sets sharing one API. Do not compute dark colors at runtime by inversion or opacity. A useful hierarchy is:
  - Light: canvas warm gray → white section → slightly tinted raised/input surfaces.
  - Dark: near-black canvas → progressively lighter section/input/raised surfaces.
- Tune every semantic pair independently (`successContainer` + `onSuccessContainer`, etc.). In dark mode, use a deep tinted container with a light chromatic foreground; in light mode, use a pale tinted container with a dark chromatic foreground.
- Status chroma should usually become lighter, not merely more saturated, on dark surfaces. Pure white and fully saturated neon colors create glare and visual competition during long use.
- Camera preview is a special dark/mixed-content surface. Give the scan reticle a two-part treatment (high-contrast light/dark halo plus semantic stroke) so it remains visible over packages of any color; do not assume one brand color will contrast with live video.

### Gaps
- Exact dark-theme luminance steps depend on OLED/LCD hardware, store illumination, and Flutter rendering. Device testing is required; no single official system provides POS-specific steps.

## What palette families best support warm/familiar plus premium/trustworthy positioning?

### Takeaway
A restrained deep navy/indigo action family over warm stone neutrals best protects operational meanings while balancing trust and warmth. Introduce warmth through neutral undertones and a small copper/amber tertiary accent, not by turning warning orange into the brand color or using semantic colors decoratively.

### Cited Findings
- Material separates primary, secondary, and tertiary accents by emphasis, while reserving error as a static semantic family; tertiary can provide controlled color expression without taking over the primary-action role. — [Material Design 3: Color roles](https://m3.material.io/styles/color/the-color-system)
- Apple says consistent meaning matters more than decorative reuse and cautions against using the interaction/brand color on noninteractive content. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
- Fluent formally separates brand from status tokens, allowing brand expression without remapping success/warning/danger meanings. — [Fluent 2: Color tokens](https://fluent2.microsoft.design/color-tokens/)
- Carbon demonstrates that mature enterprise palettes can be primarily neutral while assigning blue to interaction and separate support families to statuses. — [Carbon: Color overview](https://www.carbondesignsystem.com/building-blocks/foundations/color/overview)

### Inferences
- Recommended family: **ink/navy action + warm stone surfaces + restrained copper tertiary**. This preserves green/amber/red for operational status, feels less clinical than cool gray, and is easier to keep restrained than a multicolor brand palette.
- Candidate implementation values (starting points, not standards):

  | Semantic pair | Light scheme | Dark scheme |
  |---|---|---|
  | `actionPrimary / onActionPrimary` | `#2457A7 / #FFFFFF` | `#A9C7FF / #002E68` |
  | `actionPrimaryContainer / on...` | `#D9E5FF / #0A3677` | `#123E7C / #D9E5FF` |
  | `successContainer / on...` | `#D9F4E5 / #125A38` | `#093823 / #7DDBA7` |
  | `warningContainer / on...` | `#FFE8C2 / #713D00` | `#4B2800 / #FFCA80` |
  | `errorContainer / on...` | `#FEE4E2 / #8F1D16` | `#5B1713 / #FFB4AB` |
  | `infoContainer / on...` | `#E6EEFF / #174A9C` | `#173D78 / #C7D7FF` |
  | `tertiaryCopper / on...` | `#8B4F32 / #FFFFFF` | `#FFB596 / #55220F` |
- Copper should appear in brand moments, badges, or premium accents—not for low-stock warnings. If warning and copper cannot be discriminated instantly in contextual testing, drop copper from operational screens and keep it to onboarding, receipts, or marketing surfaces.
- An alternative is deep teal action + warm neutral surfaces, but it risks collision with green success. Use it only if action and success remain distinguishable under common color-vision deficiencies and in grayscale, supported by icons/text.
- Suggested comparison table for the final design decision:

  | Candidate | Action/status separation | Warmth | Premium restraint | Dark-mode robustness | Main risk |
  |---|---:|---:|---:|---:|---|
  | Navy + stone + copper | High | High | High | High | Copper may resemble warning |
  | Indigo + neutral gray | High | Medium | High | High | Can feel generic/cool |
  | Teal + cream | Medium | High | Medium-high | High | Teal/green success collision |
  | Green brand + stone | Low | High | Medium | Medium | Action/success ambiguity |

### Gaps
- “Warm,” “premium,” and “trustworthy” are positioning judgments, not universal perceptual facts. No generic color-psychology claims were used; the final family should be tested with target merchants and across regional/cultural contexts.
- The proposed hex values have not yet been checked in the final font sizes, component states, camera overlay, device gamut, or high-contrast accessibility mode. Each adjacent pair needs automated contrast tests plus on-device review.
