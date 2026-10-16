# Accessible color systems for an operational Android retail app

## What do WCAG 2.2, Material Design 3, and authoritative human-factors guidance require or recommend?

### Takeaway
Treat WCAG 2.2 AA as the minimum acceptance gate and Material 3 roles as the implementation model. For a rapid-use inventory/billing app, color must never carry transaction state by itself; text, icons, shape/border, position, and accessibility semantics must repeat the meaning.

### Cited Findings
- WCAG 2.2 SC 1.4.3 (Level AA) requires at least **4.5:1** contrast for normal text and **3:1** for large text; SC 1.4.6 (AAA) raises these to **7:1** and **4.5:1** respectively. Large text is at least 18 pt regular or 14 pt bold (approximately 24 CSS px or 18.66 CSS px). — [WCAG 2.2](https://www.w3.org/TR/WCAG22/#contrast-minimum); [W3C Technique G145](https://www.w3.org/WAI/WCAG22/Techniques/general/G145)
- WCAG SC 1.4.11 (Level AA) requires a **3:1** contrast ratio against adjacent colors for the visual information needed to identify controls and their states, and for essential graphical objects. Decorative or inactive elements are excepted. — [W3C Understanding 1.4.11](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)
- WCAG SC 1.4.1 (Level A) prohibits color as the only visual means of conveying information, indicating an action, prompting a response, or distinguishing an element. W3C recommends adding shape, text, or pattern; required/error fields shown only by color are an explicit failure. — [W3C Understanding 1.4.1](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html)
- When an input error is automatically detected, WCAG SC 3.3.1 requires the item to be identified and the error described in text; color or an icon may supplement that description. — [W3C Understanding 3.3.1](https://www.w3.org/WAI/WCAG22/Understanding/error-identification)
- WCAG 2.2 requires a visible keyboard focus indicator (SC 2.4.7). The AAA Focus Appearance criterion specifies an indicator area at least equivalent to a 2 CSS-pixel perimeter and a 3:1 change of contrast; focus indicators are also subject to AA non-text adjacent contrast when author-styled. — [W3C Understanding 2.4.13](https://www.w3.org/WAI/WCAG22/Understanding/focus-appearance)
- Material 3 defines semantic color roles (primary, secondary, tertiary, error, surface, outline) and paired `on-*` foreground roles. It warns that mixing roles outside their intended pairs can break accessibility, especially under dynamic/user contrast changes. — [Material 3: Color roles](https://m3.material.io/styles/color/roles)
- Material 3 targets 4.5:1 for small text and 3:1 for large text. It says hyperlinks must be underlined as well as colored. — [Material 3: Applying typography](https://m3.material.io/styles/typography/applying-type)
- Material 3 assigns `surface` to the base background; five ordered `surface-container-*` roles create nested hierarchy; `outline` is for important target boundaries, while `outline-variant` is decorative and must not be the sole boundary of a target unless internal content supplies sufficient contrast. — [Material 3: Color roles](https://m3.material.io/styles/color/roles)
- Material 3 keeps error colors static in hue across dynamic schemes while adapting their tones for light/dark themes, supporting stable semantics without freezing an inaccessible literal hex value. — [Material 3: Color roles](https://m3.material.io/styles/color/roles)
- ISO 9241-125 contains explicit guidance on “redundant colour coding”; FAA human-factors research for operational status displays likewise recommends color as a redundant code because surrounding colors and viewing conditions influence perception. — [DIN EN ISO 9241-125 preview](https://www.normsplash.com/FreeDownload/157484292/DIN-EN-ISO-9241-125-2018-en.PDF); [FAA, *Visual Coding of Status for Technical Operations Systems*](https://hf.tc.faa.gov/publications/2004-visual-coding-of-status-for-technical-operations-systems/full_text.pdf)

### Inferences
- Acceptance tests should require 4.5:1 for every ordinary label, price, quantity, SKU, placeholder that conveys needed information, and button label; use 3:1 only for genuinely large text. Aim toward 7:1 for dense, mission-critical totals and stock counts where feasible, because AA is a floor, not an operational optimum.
- Every state needs at least two visible channels: e.g. `Error` + warning icon + “Payment failed”; `Paid` + check icon + label; `Low stock` + icon/label; selected row + fill plus border/checkmark. Expose the same state programmatically to assistive technology.
- Define semantic tokens rather than literal colors: `surface`, ordered containers, `on-surface`, `primary/action`, `error`, plus app-specific `success`, `warning`, and `info`, each with container/on-container pairs verified independently in light, dark, and increased-contrast modes.
- Do not let Android dynamic color recolor operational success/warning/error meanings unpredictably. If dynamic color is offered, confine it to non-critical brand/accent roles and retest every intended pair.
- Touch-first Android still needs obvious focus for hardware keyboards, barcode-scanner key events, switches, and accessibility navigation. Use a solid, high-contrast outline rather than a subtle tint or shadow.

### Gaps
- WCAG is technology-neutral and primarily written for web content; it is a strong measurable baseline for native Android UI, but it does not specify a retail-task-specific contrast premium above AA.
- Material 3’s statement that role pairs provide an accessible minimum 3:1 does not mean every pair is suitable for small text; small text still needs 4.5:1. Each actual foreground/background use must be tested.

## What robust evidence exists on luminance contrast, chroma, visual fatigue, dark mode, and color-only communication?

### Takeaway
Luminance contrast has firm standards and substantial perceptual support; polarity and fatigue findings are context-dependent. Evidence does not justify a universal claim that dark mode reduces fatigue, nor claims that a particular brand hue inherently makes workers calmer, faster, or more trusting.

### Cited Findings
- WCAG contrast is based on relative luminance, not hue difference: `(L1 + 0.05) / (L2 + 0.05)`, ranging from 1:1 to 21:1. Therefore two vivid hues can still fail if their luminances are similar. — [W3C Understanding 1.4.11](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)
- Controlled ergonomics research reports a “positive polarity advantage”: dark text on a light background produced better proofreading performance and smaller pupils, consistent with a sharper retinal image. — [Piepenbrock, Mayr & Buchner, 2014, PubMed](https://pubmed.ncbi.nlm.nih.gov/25135324/)
- A glance-reading experiment varying ambient illumination, polarity, and letter size found the positive-polarity advantage clear in dark illumination but only nominal in bright illumination, illustrating that polarity effects depend on task and environment. — [Dobres et al., 2017](https://jdobr.es/pdf/Dobres-etal-2017-Ambient.pdf)
- A systematic review of electronic-display comfort found heterogeneous results across display type, polarity, luminance, task, and exposure duration; its synthesis does not support a single universally least-fatiguing polarity. — [Digital Display Preference for Visual Comfort: systematic review](https://pmc.ncbi.nlm.nih.gov/articles/PMC10512131/)
- Android’s official guidance says dark theme can help users with low vision or light sensitivity, ease low-light use, and save power depending on display technology. Android supports following the system theme, and warns apps to use theme attributes instead of hard-coded colors. — [Android Developers: Implement dark theme](https://developer.android.com/develop/ui/views/theming/darktheme)
- Material guidance advises avoiding highly saturated colors in dark themes and desaturating secondary colors as needed to preserve text contrast. — [Android/Material color guidance](https://developer.android.com/design/ui/wear/guides/m2-5/styles/color)
- For color-vision deficiency, the robust requirement is redundant encoding, not merely choosing a supposedly “color-blind safe” red/green pair: WCAG explicitly notes that users see colors differently and requires another visual means. — [W3C Understanding 1.4.1](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html)
- Research on chromatic visual discomfort is much narrower than common design claims. One controlled study found greater discomfort from highly saturated red in **flickering** stimuli, but this does not establish that all saturated red in static interfaces causes fatigue. — [Ye et al., *Visual discomfort and chromatic flickers*, PubMed](https://pubmed.ncbi.nlm.nih.gov/39571407/)

### Inferences
- Optimize critical distinctions in luminance first; hue/chroma are secondary identifiers. Check the UI in grayscale and with protan/deutan/tritan simulations, then conduct real-user tests because simulation does not reproduce an individual’s perception.
- Offer both light and dark themes and respect the Android system setting. For a repeatedly scanned operational screen, do not automatically make dark mode the default on “eye strain” grounds; user choice and environmental fit are better supported.
- In dark mode use dark gray layered surfaces rather than an undifferentiated pure-black canvas, and reserve high-chroma accents for small, infrequent emphasis. Recompute every `on-*` pair rather than inverting colors mechanically.
- Avoid large fields of saturated brand color, colored body text, and multiple competing accents. This follows Material’s hierarchy/contrast model; any stronger claim that a particular hue directly improves productivity or reduces fatigue should be labeled speculative.
- Never encode `in stock/out`, `paid/unpaid`, `synced/offline`, or `success/error` only as green/red. Labels, conventional icons, boundaries, and stable placement make these states scannable for everyone, including users with CVD and users viewing a washed-out screen.

### Gaps
- No strong generalizable evidence was found for an ideal chroma or saturation numeric threshold for static mobile operational UIs.
- “Blue means trust,” “green increases efficiency,” and similar color-psychology claims are culturally and contextually weak compared with contrast, redundancy, and task-testing evidence; they should not constrain this palette.
- Published polarity/fatigue studies use different devices, tasks, ambient conditions, and exposure times. They support theme choice and contextual testing, not a universal winner.

## What practical constraints matter for affordable Android screens, bright shop lighting, and fast scanning/billing tasks?

### Takeaway
Ambient reflections reduce effective screen contrast, and low-cost devices vary in brightness, gamut, calibration, viewing angle, and panel technology. Design for degraded conditions: a high-contrast light operational theme, few surface tones, large luminance steps, and persistent redundant feedback.

### Cited Findings
- A mobile-display study tested ambient illumination up to 20,000 lux and reported that ambient light degrades perceived contrast/color appearance; ambient contrast ratio is a key measure of sunlight readability. — [Lee et al., *Effects of high ambient illuminations on image quality in mobile displays*](https://www.sciencedirect.com/science/article/abs/pii/S0030402620305106)
- Research measuring mobile LCD readability under 200 versus 10,000 lux found that the optimum display luminance increased from 50 cd/m² to 160 cd/m², demonstrating that suitable display luminance rises sharply with ambient illumination. — [Kubota, *Picture Quality and Readability of LCDs for Mobile Telephones*](https://cir.nii.ac.jp/crid/1390001205098071424)
- Experimental work on mobile visual comfort found that ambient illuminance, display luminance, and text/background contrast all significantly affect comfort; under higher ambient light, higher display brightness was preferred. — [*Effects of Display and Ambient Illuminance on Visual Comfort for Reading on a Mobile Device*](https://library.imaging.org/admin/apis/public/api/ist/website/downloadArticle/cic/29/1/art00009)
- Android’s accessibility guidance instructs designers to check color contrast and text sizing and ensure components are visually distinguishable. — [Android Developers: Accessibility](https://developer.android.com/design/ui/mobile/guides/foundations/accessibility)
- Material’s surface system deliberately provides ordered neutral containers for hierarchy, while reserving accent roles for emphasis and warning against misuse of low-contrast outline variants as control boundaries. — [Material 3: Color roles](https://m3.material.io/styles/color/roles)

### Inferences
- Make light theme the initial operational default in bright retail environments, while respecting a saved/system dark preference. Use near-white rather than glaring colored canvases, near-black primary text, and comfortably exceed AA on totals, quantity, stock, and payment state.
- Do not rely on subtle adjacent grays, elevation shadows, translucency, thin 1-pixel hairlines, or low-opacity text: glare, poor viewing angles, screen protectors, fingerprints, and inconsistent panels can erase them. Use fewer hierarchy levels with visibly separated tones and/or dividers.
- Keep the action palette sparse: one persistent primary action color; neutral secondary actions; semantic colors reserved for actual status. Repeated high-chroma badges everywhere destroy preattentive priority.
- Validate on representative low-cost LCD and OLED phones, at minimum/typical/max brightness, with auto-brightness on and off, through a common screen protector, at oblique angles, and under actual shop lighting. Include fast scan-to-cart, quantity edit, discount, payment failure, offline/sync, and receipt-complete tasks.
- Test screenshots in grayscale and CVD simulations, but also run timed task tests with users. Record missed statuses, wrong taps, correction time, and whether success/error is recognized without naming the color.
- Suggested palette gates before selection: all critical ordinary text ≥4.5:1 (prefer ≥7:1 where practical); control/state boundaries and focus ≥3:1 against adjacent surfaces; every semantic status has label/icon/shape redundancy; all pairs pass in both themes; no disabled-looking low contrast for enabled secondary actions; hierarchy survives grayscale and bright-light device testing.

### Gaps
- No authoritative source sets one safe “cheap Android” peak-brightness, gamut, or ambient-lux assumption; the device market is heterogeneous. Procurement/device analytics and physical testing are necessary.
- WCAG’s mathematically computed contrast uses specified colors and does not model glare, panel reflectance, screen protectors, reduced brightness, or off-axis viewing. Passing WCAG is necessary but cannot substitute for on-device environmental validation.
- The cited luminance optima come from particular older mobile LCDs and controlled studies; use them as evidence of the direction of the ambient-light effect, not as universal production brightness targets.
