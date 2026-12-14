import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/upad_settings.dart';

class ResolvedColorSchemes {
  const ResolvedColorSchemes({required this.light, required this.dark});

  final ColorScheme light;
  final ColorScheme dark;
}

ColorScheme applyOledSurface(ColorScheme scheme, bool oledDark) {
  if (!oledDark || scheme.brightness != Brightness.dark) {
    return scheme;
  }
  return scheme.copyWith(
    surface: Colors.black,
    surfaceContainerLowest: Colors.black,
    surfaceContainerLow: const Color(0xFF0A0A0A),
    surfaceContainer: const Color(0xFF121212),
    surfaceContainerHigh: const Color(0xFF1A1A1A),
    surfaceContainerHighest: const Color(0xFF222222),
  );
}

ResolvedColorSchemes buildSeedSchemes(UpadSettings settings) {
  final light = ColorScheme.fromSeed(
    seedColor: settings.seedColor,
    brightness: Brightness.light,
    dynamicSchemeVariant: settings.schemeVariant,
  );
  final dark = applyOledSurface(
    ColorScheme.fromSeed(
      seedColor: settings.seedColor,
      brightness: Brightness.dark,
      dynamicSchemeVariant: settings.schemeVariant,
    ),
    settings.oledDark,
  );
  return ResolvedColorSchemes(light: light, dark: dark);
}

Future<ResolvedColorSchemes> buildSchemesFromImageBytes({
  required Uint8List imageBytes,
  required DynamicSchemeVariant variant,
  required bool oledDark,
}) async {
  final provider = MemoryImage(imageBytes);
  final schemes = await Future.wait([
    ColorScheme.fromImageProvider(
      provider: provider,
      brightness: Brightness.light,
      dynamicSchemeVariant: variant,
    ),
    ColorScheme.fromImageProvider(
      provider: provider,
      brightness: Brightness.dark,
      dynamicSchemeVariant: variant,
    ),
  ]);
  return ResolvedColorSchemes(
    light: schemes[0],
    dark: applyOledSurface(schemes[1], oledDark),
  );
}

String schemeVariantLabel(DynamicSchemeVariant variant) {
  return switch (variant) {
    DynamicSchemeVariant.tonalSpot => 'Tonal spot',
    DynamicSchemeVariant.fidelity => 'Fidelity',
    DynamicSchemeVariant.monochrome => 'Monochrome',
    DynamicSchemeVariant.neutral => 'Neutral',
    DynamicSchemeVariant.vibrant => 'Vibrant',
    DynamicSchemeVariant.expressive => 'Expressive',
    DynamicSchemeVariant.content => 'Content',
    DynamicSchemeVariant.rainbow => 'Rainbow',
    DynamicSchemeVariant.fruitSalad => 'Fruit salad',
  };
}

Color resolveCanvasFillColor(ColorScheme colorScheme, UpadSettings settings) {
  switch (settings.canvasSurfaceMode) {
    case CanvasSurfaceMode.theme:
      return colorScheme.surfaceContainerLowest;
    case CanvasSurfaceMode.tinted:
      return Color.alphaBlend(
        colorScheme.primary.withValues(alpha: 0.08),
        colorScheme.surfaceContainerLowest,
      );
    case CanvasSurfaceMode.custom:
      return settings.canvasCustomColor;
  }
}

Color resolveActiveSurfaceColor(
  ColorScheme colorScheme,
  UpadSettings settings,
) {
  switch (settings.canvasSurfaceMode) {
    case CanvasSurfaceMode.theme:
      return colorScheme.surface;
    case CanvasSurfaceMode.tinted:
      return Color.alphaBlend(
        colorScheme.primary.withValues(alpha: 0.05),
        colorScheme.surface,
      );
    case CanvasSurfaceMode.custom:
      return Color.alphaBlend(
        Colors.white.withValues(alpha: 0.04),
        settings.canvasCustomColor,
      );
  }
}

Color resolveOutlineColor(ColorScheme colorScheme, UpadSettings settings) {
  switch (settings.outlineColorMode) {
    case OutlineColorMode.subtle:
      return colorScheme.outlineVariant;
    case OutlineColorMode.outline:
      return colorScheme.outline;
    case OutlineColorMode.accent:
      return colorScheme.primary;
    case OutlineColorMode.tertiary:
      return colorScheme.tertiary;
    case OutlineColorMode.contrast:
      return colorScheme.onSurface;
    case OutlineColorMode.custom:
      return settings.outlineCustomColor;
  }
}
