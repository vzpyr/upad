# Authoritative Design System — Pure Zero-Override Material 3

> **CRITICAL DIRECTIVE FOR AI CODING AGENTS:**
> This document is the single source of truth for UI architecture in this repository. You must apply these rules dynamically across all existing and future files.
>
> 1. **ZERO `ThemeData` OVERRIDES.** `ThemeData` may only configure `useMaterial3: true`, `colorScheme`, and `fontFamily` (if a custom font is already used by the project). Do not add or keep any component sub-themes (`*Theme` or `*ThemeData`).
> 2. **ZERO WIDGET STYLING OVERRIDES.** Never pass visual override parameters (`style`, `shape`, `padding`, `margin`, `elevation`, `visualDensity`, `constraints`, `clipBehavior`, `width`, `height`, `size`, `iconSize`) to standard Flutter Material 3 widgets.
> 3. **CLOSED SPATIAL & BREAKPOINT SCALE.** The entire codebase may only use the 6 canonical Material 3 even spacing values (`4, 8, 12, 16, 24, 32`) and the 2 canonical Material 3 window size breakpoints (`600, 840`). Creating new design tokens or using raw numbers (like `5`, `10`, `15`) is strictly forbidden.
> 4. **PRESERVE BEHAVIOR, STRIP VISUAL OVERRIDES.** Never delete custom app mechanics, custom route/coordinate animations, custom painters, or layout algorithms. Instead, preserve their behavioral logic while stripping any hardcoded visual overrides inside them.
> 5. **CODE BLOCK EXCEPTIONS (EXPLICIT USER AUTHORIZATION).** Code blocks are explicitly authorized to: (a) bundle and apply `'Google Sans Code'` (`fontFamily: SensusTheme.codeFontFamily`) via `textTheme.<role>.copyWith(fontFamily: SensusTheme.codeFontFamily)` while keeping native `fontSize`/`height`/`letterSpacing`; (b) use adaptive light/dark semantic syntax-highlighting token colors (with container surfaces still using native `ColorScheme` roles); and (c) enforce a bounded internal scroll viewport (`maxHeight`) with synchronized vertical/horizontal scrolling and 1:1 aligned line numbers, language picker, and copy button. Do not strip or flatten these features.

---

## 1. Pure Native `ThemeData` Rule

Locate the project's theme definition. We do not maintain a custom UI library or patch Material 3 component themes.
* `ThemeData` must contain **zero** component-level theme overrides (remove all `cardTheme`, `dialogTheme`, `bottomSheetTheme`, `iconTheme`, `appBarTheme`, `inputDecorationTheme`, etc.).
* Let Flutter's native `useMaterial3: true` implementation dictate all component shapes, elevations, paddings, and sizes globally.

```dart
ThemeData(
  useMaterial3: true,
  colorScheme: colorScheme,
  // Keep fontFamily ONLY if already configured in the project
)
```

---

## 2. The Closed Token Architecture

Locate the project's design token file(s). Delete all token classes or constants related to **motion/durations, opacity/alpha, stroke/border widths, elevations, icon sizes, shapes/radii, and arbitrary widget metrics/dimensions**.

Only two token categories are permitted to exist in the entire codebase:

### A. Canonical Material 3 Spatial Scale (The Only 6 Spacing Values)
Used **exclusively** for external layout separation (`Padding`, `SizedBox`, `SliverPadding`, and grid/list gaps). Never add new values to this scale.
* `xs = 4.0`
* `sm = 8.0`
* `md = 12.0`
* `lg = 16.0`
* `xl = 24.0`
* `xxl = 32.0`

*(If zero spacing is needed, use Flutter's built-in `EdgeInsets.zero` or `SizedBox.shrink()`).*

### B. Canonical Material 3 Window Breakpoints (The Only 2 Layout Widths)
Used **exclusively** for top-level responsive layout constraints. Never add widget-specific widths or heights.
* `compactMaxWidth = 600.0`
* `mediumMaxWidth = 840.0`

---

## 3. Native Flutter M3 Replacements (Zero Custom Tokens)

Instead of custom tokens or raw literals, always use Flutter's built-in Material 3 APIs from `package:flutter/material.dart`:

1. **Motion & Durations:**
   Never instantiate `Duration(milliseconds: ...)` for UI animations or use custom motion tokens. Always use Flutter's native M3 `Durations` and `Easing` classes:
   * Micro-interactions: `Durations.short3` or `Durations.short4` with `Easing.standard`
   * Standard transitions: `Durations.medium1` with `Easing.standard`
   * Entering / Expanding transitions: `Durations.medium2` with `Easing.emphasizedDecelerate`
   * Exiting / Collapsing transitions: `Durations.short4` with `Easing.emphasizedAccelerate`

2. **Color & Surface Hierarchy (No Opacity Hacks):**
   Never use `.withOpacity(...)`, `.withValues(alpha: ...)`, or custom opacity constants for UI surfaces, borders, or text hierarchy. Always use semantic `ColorScheme` roles:
   * Surfaces: `surface`, `surfaceContainerLowest`, `surfaceContainerLow`, `surfaceContainer`, `surfaceContainerHigh`, `surfaceContainerHighest`
   * Content: `onSurface`, `onSurfaceVariant`
   * Borders & Dividers: `outline`, `outlineVariant`

3. **Shapes:**
   * Never pass `shape:` or `borderRadius:` to any Material 3 widget.
   * If a custom floating surface or container requires a pill shape, use Flutter's built-in `const StadiumBorder()`.
   * If a custom non-M3 surface requires rounded corners, clip it by wrapping it inside a standard M3 `Card(clipBehavior: Clip.antiAlias)` or let its parent container clip it natively rather than inventing custom radius tokens.

4. **Icons & Typography:**
   * Never pass `size:` to `Icon` or `iconSize:` to `IconButton`. Let the native M3 default (`24.0`) apply universally.
   * Never pass `fontSize`, `height`, or `letterSpacing` to `TextStyle`. Always use `Theme.of(context).textTheme.<role>` (`display*`, `headline*`, `title*`, `body*`, `label*`).

---

## 4. Dynamic Classification: What to Keep vs. What to Refactor

When inspecting any file in the codebase, classify every custom class using the following universal rule:

### Category A — Custom Behavioral, Choreography & Layout Architecture (**ALWAYS PRESERVE**)
Any custom class, widget, delegate, or route that implements **behavior, spatial math, or interaction mechanics not natively provided by a single M3 widget** must be preserved:
* **Custom Route & Coordinate Transitions:** Any transition that interpolates geometry dynamically (e.g., reading `RenderBox` positions/sizes, using `Rect.lerp`, or animating between different origin and destination elements).
* **Custom Layout Algorithms:** Multi-column/masonry grids, responsive wrappers, or custom `RenderObject` / `CustomMultiChildLayout` / `Sliver` implementations.
* **Custom Interactive Surfaces & Canvases:** Freehand drawing (`CustomPainter` / gesture canvases), expandable action menus, floating contextual toolbars, or interactive code block editors (`NoteCodeBlockView` with bounded vertical scroll viewport `maxHeight`, horizontal scroll, 1:1 aligned line numbers, language selector, copy button, `Google Sans Code` monospace font, and adaptive syntax highlighting).

**How to refactor Category A without breaking behavior:**
Keep all structural math, dynamic runtime calculations (`Rect`, `Offset`, `Size`, matrix transforms, aspect ratios), gesture handlers, and state logic 100% intact. Only replace hardcoded styling tokens inside them (such as replacing custom durations with native `Durations.*`, custom opacities with `ColorScheme` roles, and arbitrary paddings with the 6 canonical spacing tokens).

### Category B — Redundant Visual Wrappers & Component Overrides (**ALWAYS REPLACE OR STRIP**)
Any custom code that merely restyles, re-pads, or manually reconstructs an existing Material 3 component must be simplified to native M3:
* If a custom widget manually combines `Container`/`Material` + `Row` + `TextField` to mimic a search bar, replace its UI structure with Flutter's native `SearchBar`.
* If a standard M3 widget (`Card`, `IconButton`, `FloatingActionButton`, `Chip`, `Dialog`, `BottomSheet`, `AppBar`, `NavigationBar`) is given explicit `padding`, `shape`, `elevation`, `size`, `width`, or `height` parameters, **delete those parameters** so the widget reverts to pure M3 defaults.
* If a borderless editor `TextField` is needed inside a custom canvas surface, use only `const InputDecoration.collapsed(hintText: ...)` with zero custom `EdgeInsets` overrides.

---

## 5. Autonomous Execution Protocol (How to Refactor the Codebase)

When instructed to align the codebase with this design system, follow this exact sequence:

1. **Audit & Discovery:**
   Scan `lib/` to locate the theme configuration, token definitions, custom transitions/animations, and UI widgets.
2. **Purge Theme Overrides:**
   Strip all component sub-theme overrides from `ThemeData` as defined in Section 1.
3. **Lock Down the Token File(s):**
   Remove all non-conforming token classes (motion, opacity, stroke, elevation, icon size, shape, and arbitrary widget metrics), leaving **only** the 6 canonical spacing values (`4, 8, 12, 16, 24, 32`) and 2 window breakpoints (`600, 840`) as defined in Section 2.
4. **Resolve All Analyzer Errors via Native M3 (Zero Shortcuts):**
   Run `flutter analyze`. Every compiler error pointing to a deleted token or override is a violation detector. Do **not** inline the old number or recreate the deleted token:
   * **Deleted size/iconSize/width/height token?** Delete the parameter so the widget sizes itself natively.
   * **Deleted shape/radius token?** Delete the `shape` parameter on M3 widgets, or use `const StadiumBorder()` on custom floating pill surfaces.
   * **Deleted motion token?** Replace with Flutter's native `Durations.*` and `Easing.*`.
   * **Deleted opacity/stroke/elevation token?** Replace with native `ColorScheme` surface/outline roles and native M3 component elevations.
   * **Deleted or non-canonical spacing value (`1`, `2`, `5`, `10`, `15`, `20`, `48`, `64`, `88`, etc.)?** Snap to the nearest of the 6 canonical spacing values (`4, 8, 12, 16, 24, 32`) or use native `Scaffold` layout slots instead of manual offset padding.
5. **Final Verification:**
   Run `flutter analyze` and `flutter test` until the entire repository compiles with zero errors, zero warnings, and zero raw design numbers in UI code.
