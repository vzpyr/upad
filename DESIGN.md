# Authoritative Design System — Pure Geometry & Material 3

> **CRITICAL DIRECTIVE FOR AI CODING AGENTS:**
> This document is the single source of truth for layout dimensions, spacing, typography rules, motion, and Material 3 component structure.
>
> 1. **PURE NATIVE `ThemeData`.** `ThemeData` configures `useMaterial3: true`, optional `fontFamily`, and `colorScheme` only. Do not add component sub-themes (`*Theme` or `*ThemeData`).
> 2. **ZERO WIDGET GEOMETRY OVERRIDES.** Do not pass arbitrary visual override parameters (`style`, `padding`, `margin`, `elevation`, `visualDensity`, `constraints`, `width`, `height`, `size`, `iconSize`) to standard Flutter Material 3 controls (`Button`, `IconButton`, `Dialog`, `ListTile`, `SwitchListTile`, `Slider`, `SegmentedButton`, `Chip`).
> 3. **CLOSED SPATIAL & BREAKPOINT SCALE.** Structural spacing in UI code may only use the 6 canonical Material 3 spacing values (`4, 8, 12, 16, 24, 32`) plus `0`, and the 2 canonical Material 3 window size breakpoints (`600, 840`).
> 4. **UNIFORM PERIMETER & CONCENTRIC RADII.** Outer padding around top-level chrome and primary surfaces must remain visually uniform on all four sides (compensating for touch-target padding on interactive controls so visual edges align symmetrically). When corner radius is user-configurable, nested outlines inside a rounded surface must share the matching corner radius.
> 5. **COLOR & VISUAL LAYERING.** Color palettes, `DynamicSchemeVariant` algorithms, pure-black dark surfaces, decorative media layers, and bespoke `CustomPaint` visualizations live outside standard component geometry and sub-theme overrides.

---

## 1. Pure Native `ThemeData` Rule

`ThemeData` must contain zero component-level sub-theme overrides (`cardTheme`, `dialogTheme`, `bottomSheetTheme`, `iconTheme`, `appBarTheme`, `inputDecorationTheme`, etc.):

```dart
ThemeData(
  useMaterial3: true,
  fontFamily: fontFamily,
  colorScheme: colorScheme,
)
```

All color customization (seed colors, `DynamicSchemeVariant` selection, image-derived schemes, and pure-black OLED surface mapping) belongs inside `colorScheme`. Top-level containers may use transparent fills when compositing underlying visual layers.

---

## 2. The Closed Spatial & Breakpoint Scale

### A. Canonical Material 3 Spatial Scale
Used for external layout separation, user-selectable outer margin presets, and container gaps:
* `0.0` (edge-to-edge)
* `xs = 4.0`
* `sm = 8.0`
* `md = 12.0`
* `lg = 16.0`
* `xl = 24.0`
* `xxl = 32.0`

### B. Canonical Material 3 Window Breakpoints
* `compactMaxWidth = 600.0`
* `mediumMaxWidth = 840.0`

---

## 3. Native Flutter M3 Motion, Typography & Icons

1. **Motion & Durations:**
   Always use Flutter's native `Durations` and `Easing` classes for UI animations (`Durations.short3`, `Durations.short4`, `Durations.medium1`, `Durations.medium2` with `Easing.standard` / `Easing.emphasizedDecelerate` / `Easing.emphasizedAccelerate`).
2. **Surface Clipping:**
   Use `Card(clipBehavior: Clip.antiAlias)` for standard M3 surfaces or `Material(type: MaterialType.card, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)), clipBehavior: Clip.antiAlias)` when user-configurable corner radius or zero hidden margin is required.
3. **Icons & Typography:**
   Never pass `size:` to `Icon` or `iconSize:` to `IconButton`, and never pass `fontSize`, `height`, or `letterSpacing` to `TextStyle`. Always use `Theme.of(context).textTheme.<role>`.

---

## 4. Custom Rendering Surfaces

App-specific `CustomPaint` canvases, procedural effects, and underlying visual layers manage their own drawing geometry, grids, outlines, and shaders internally while respecting the active `ColorScheme`, configured corner radius, and container bounds.
