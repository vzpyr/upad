import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_tokens.dart';

enum PencilGestureAction { disabled, toggleEraser, penButton1, penButton2 }

enum PressureCurve { linear, soft, firm }

enum AppThemePreference { system, light, dark }

enum ColorSourceMode { preset, custom, backdrop }

enum OuterSpacing { compact, standard, spacious }

enum BackgroundPlacement { none, drawingArea, surrounding, both }

enum BackgroundFit { cover, contain, fill, fitWidth, fitHeight, none }

enum CanvasSurfaceMode { theme, tinted, custom }

enum CanvasGridStyle { none, dots, lines }

enum ReticleStyle {
  standard,
  dot,
  glowingDot,
  laserPointer,
  crosshair,
  crossRing,
  ring,
}

enum ReticleSize { small, medium, large }

enum ReticleColorMode { accent, contrast, tertiary, custom }

class ColorPreset {
  const ColorPreset(this.label, this.color);

  final String label;
  final Color color;
}

const List<ColorPreset> kMaterialColorPresets = [
  ColorPreset('Red', Color(0xFFF44336)),
  ColorPreset('Pink', Color(0xFFE91E63)),
  ColorPreset('Purple', Color(0xFF9C27B0)),
  ColorPreset('Deep purple', Color(0xFF673AB7)),
  ColorPreset('Indigo', Color(0xFF3F51B5)),
  ColorPreset('Blue', Color(0xFF2196F3)),
  ColorPreset('Cyan', Color(0xFF00BCD4)),
  ColorPreset('Teal', Color(0xFF009688)),
  ColorPreset('Green', Color(0xFF4CAF50)),
  ColorPreset('Lime', Color(0xFFCDDC39)),
  ColorPreset('Amber', Color(0xFFFFC107)),
  ColorPreset('Orange', Color(0xFFFF9800)),
  ColorPreset('Brown', Color(0xFF795548)),
  ColorPreset('Blue grey', Color(0xFF607D8B)),
];

class UpadSettings {
  const UpadSettings({
    this.port = 49200,
    this.allowNetwork = false,
    this.themePreference = AppThemePreference.system,
    this.fullscreen = false,
    this.showAppTitle = true,
    this.appTitle = 'uPad',
    this.outerSpacing = OuterSpacing.standard,
    this.cornerRadius = 12.0,
    this.oledDark = false,
    this.schemeVariant = DynamicSchemeVariant.tonalSpot,
    this.colorSource = ColorSourceMode.preset,
    this.seedColorValue = 0xFF3F51B5,
    this.backgroundImageBase64,
    this.backgroundPlacement = BackgroundPlacement.drawingArea,
    this.backgroundFit = BackgroundFit.cover,
    this.drawingBlur = 0.0,
    this.drawingDim = 0.0,
    this.drawingOpacity = 1.0,
    this.surroundingBlur = 0.0,
    this.surroundingDim = 0.0,
    this.surroundingOpacity = 1.0,
    this.canvasSurfaceMode = CanvasSurfaceMode.theme,
    this.canvasCustomColorValue = 0xFF1C1B1F,
    this.canvasGridStyle = CanvasGridStyle.none,
    this.doubleTapAction = PencilGestureAction.toggleEraser,
    this.squeezeAction = PencilGestureAction.penButton1,
    this.transmitHover = true,
    this.transmitTilt = true,
    this.transmitRoll = true,
    this.pressureCurve = PressureCurve.linear,
    this.fillDrawingArea = false,
    this.showAreaOutline = true,
    this.outlineWidth = 1.5,
    this.showCursorReticle = true,
    this.reticleStyle = ReticleStyle.standard,
    this.reticleSize = ReticleSize.medium,
    this.reticleColorMode = ReticleColorMode.accent,
    this.reticleCustomColorValue = 0xFFFF3B30,
    this.reticleOpacity = 1.0,
    this.keepScreenAwake = true,
  });

  final int port;
  final bool allowNetwork;
  final AppThemePreference themePreference;
  final bool fullscreen;
  final bool showAppTitle;
  final String appTitle;
  final OuterSpacing outerSpacing;
  final double cornerRadius;
  final bool oledDark;
  final DynamicSchemeVariant schemeVariant;
  final ColorSourceMode colorSource;
  final int seedColorValue;
  final String? backgroundImageBase64;
  final BackgroundPlacement backgroundPlacement;
  final BackgroundFit backgroundFit;
  final double drawingBlur;
  final double drawingDim;
  final double drawingOpacity;
  final double surroundingBlur;
  final double surroundingDim;
  final double surroundingOpacity;
  final CanvasSurfaceMode canvasSurfaceMode;
  final int canvasCustomColorValue;
  final CanvasGridStyle canvasGridStyle;
  final PencilGestureAction doubleTapAction;
  final PencilGestureAction squeezeAction;
  final bool transmitHover;
  final bool transmitTilt;
  final bool transmitRoll;
  final PressureCurve pressureCurve;
  final bool fillDrawingArea;
  final bool showAreaOutline;
  final double outlineWidth;
  final bool showCursorReticle;
  final ReticleStyle reticleStyle;
  final ReticleSize reticleSize;
  final ReticleColorMode reticleColorMode;
  final int reticleCustomColorValue;
  final double reticleOpacity;
  final bool keepScreenAwake;

  Color get seedColor => Color(seedColorValue);
  Color get canvasCustomColor => Color(canvasCustomColorValue);
  Color get reticleCustomColor => Color(reticleCustomColorValue);

  double get outerSpacingValue => switch (outerSpacing) {
    OuterSpacing.compact => AppSpacing.sm,
    OuterSpacing.standard => AppSpacing.lg,
    OuterSpacing.spacious => AppSpacing.xl,
  };

  bool get hasBackgroundImage =>
      backgroundImageBase64 != null && backgroundImageBase64!.isNotEmpty;

  bool get showsBackgroundInDrawingArea =>
      hasBackgroundImage &&
      (backgroundPlacement == BackgroundPlacement.drawingArea ||
          backgroundPlacement == BackgroundPlacement.both);

  bool get showsBackgroundInSurrounding =>
      hasBackgroundImage &&
      (backgroundPlacement == BackgroundPlacement.surrounding ||
          backgroundPlacement == BackgroundPlacement.both);

  Uint8List? decodeBackgroundBytes() {
    final encoded = backgroundImageBase64;
    if (encoded == null || encoded.isEmpty) {
      return null;
    }
    try {
      return base64Decode(encoded);
    } catch (_) {
      return null;
    }
  }

  BoxFit get boxFit => switch (backgroundFit) {
    BackgroundFit.cover => BoxFit.cover,
    BackgroundFit.contain => BoxFit.contain,
    BackgroundFit.fill => BoxFit.fill,
    BackgroundFit.fitWidth => BoxFit.fitWidth,
    BackgroundFit.fitHeight => BoxFit.fitHeight,
    BackgroundFit.none => BoxFit.none,
  };

  ThemeMode get themeMode => switch (themePreference) {
    AppThemePreference.system => ThemeMode.system,
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
  };

  double applyPressureCurve(double raw) {
    final clamped = raw.clamp(0.0, 1.0);
    return switch (pressureCurve) {
      PressureCurve.linear => clamped,
      PressureCurve.soft => clamped * (2.0 - clamped),
      PressureCurve.firm => clamped * clamped,
    };
  }

  UpadSettings copyWith({
    int? port,
    bool? allowNetwork,
    AppThemePreference? themePreference,
    bool? fullscreen,
    bool? showAppTitle,
    String? appTitle,
    OuterSpacing? outerSpacing,
    double? cornerRadius,
    bool? oledDark,
    DynamicSchemeVariant? schemeVariant,
    ColorSourceMode? colorSource,
    int? seedColorValue,
    String? backgroundImageBase64,
    bool clearBackgroundImage = false,
    BackgroundPlacement? backgroundPlacement,
    BackgroundFit? backgroundFit,
    double? drawingBlur,
    double? drawingDim,
    double? drawingOpacity,
    double? surroundingBlur,
    double? surroundingDim,
    double? surroundingOpacity,
    CanvasSurfaceMode? canvasSurfaceMode,
    int? canvasCustomColorValue,
    CanvasGridStyle? canvasGridStyle,
    PencilGestureAction? doubleTapAction,
    PencilGestureAction? squeezeAction,
    bool? transmitHover,
    bool? transmitTilt,
    bool? transmitRoll,
    PressureCurve? pressureCurve,
    bool? fillDrawingArea,
    bool? showAreaOutline,
    double? outlineWidth,
    bool? showCursorReticle,
    ReticleStyle? reticleStyle,
    ReticleSize? reticleSize,
    ReticleColorMode? reticleColorMode,
    int? reticleCustomColorValue,
    double? reticleOpacity,
    bool? keepScreenAwake,
  }) {
    return UpadSettings(
      port: port ?? this.port,
      allowNetwork: allowNetwork ?? this.allowNetwork,
      themePreference: themePreference ?? this.themePreference,
      fullscreen: fullscreen ?? this.fullscreen,
      showAppTitle: showAppTitle ?? this.showAppTitle,
      appTitle: appTitle ?? this.appTitle,
      outerSpacing: outerSpacing ?? this.outerSpacing,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      oledDark: oledDark ?? this.oledDark,
      schemeVariant: schemeVariant ?? this.schemeVariant,
      colorSource: colorSource ?? this.colorSource,
      seedColorValue: seedColorValue ?? this.seedColorValue,
      backgroundImageBase64: clearBackgroundImage
          ? null
          : (backgroundImageBase64 ?? this.backgroundImageBase64),
      backgroundPlacement: backgroundPlacement ?? this.backgroundPlacement,
      backgroundFit: backgroundFit ?? this.backgroundFit,
      drawingBlur: drawingBlur ?? this.drawingBlur,
      drawingDim: drawingDim ?? this.drawingDim,
      drawingOpacity: drawingOpacity ?? this.drawingOpacity,
      surroundingBlur: surroundingBlur ?? this.surroundingBlur,
      surroundingDim: surroundingDim ?? this.surroundingDim,
      surroundingOpacity: surroundingOpacity ?? this.surroundingOpacity,
      canvasSurfaceMode: canvasSurfaceMode ?? this.canvasSurfaceMode,
      canvasCustomColorValue:
          canvasCustomColorValue ?? this.canvasCustomColorValue,
      canvasGridStyle: canvasGridStyle ?? this.canvasGridStyle,
      doubleTapAction: doubleTapAction ?? this.doubleTapAction,
      squeezeAction: squeezeAction ?? this.squeezeAction,
      transmitHover: transmitHover ?? this.transmitHover,
      transmitTilt: transmitTilt ?? this.transmitTilt,
      transmitRoll: transmitRoll ?? this.transmitRoll,
      pressureCurve: pressureCurve ?? this.pressureCurve,
      fillDrawingArea: fillDrawingArea ?? this.fillDrawingArea,
      showAreaOutline: showAreaOutline ?? this.showAreaOutline,
      outlineWidth: outlineWidth ?? this.outlineWidth,
      showCursorReticle: showCursorReticle ?? this.showCursorReticle,
      reticleStyle: reticleStyle ?? this.reticleStyle,
      reticleSize: reticleSize ?? this.reticleSize,
      reticleColorMode: reticleColorMode ?? this.reticleColorMode,
      reticleCustomColorValue:
          reticleCustomColorValue ?? this.reticleCustomColorValue,
      reticleOpacity: reticleOpacity ?? this.reticleOpacity,
      keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
    );
  }

  static Future<UpadSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return UpadSettings(
      port: prefs.getInt(_keyPort) ?? 49200,
      allowNetwork: prefs.getBool(_keyAllowNetwork) ?? false,
      themePreference:
          AppThemePreference.values[(prefs.getInt(_keyTheme) ?? 0).clamp(
            0,
            AppThemePreference.values.length - 1,
          )],
      fullscreen: prefs.getBool(_keyFullscreen) ?? false,
      showAppTitle: prefs.getBool(_keyShowAppTitle) ?? true,
      appTitle: prefs.getString(_keyAppTitle) ?? 'uPad',
      outerSpacing:
          OuterSpacing.values[(prefs.getInt(_keyOuterSpacing) ??
                  OuterSpacing.standard.index)
              .clamp(0, OuterSpacing.values.length - 1)],
      cornerRadius: (prefs.getDouble(_keyCornerRadius) ?? 12.0).clamp(
        0.0,
        32.0,
      ),
      oledDark: prefs.getBool(_keyOledDark) ?? false,
      schemeVariant:
          DynamicSchemeVariant.values[(prefs.getInt(_keySchemeVariant) ?? 0)
              .clamp(0, DynamicSchemeVariant.values.length - 1)],
      colorSource:
          ColorSourceMode.values[(prefs.getInt(_keyColorSource) ?? 0).clamp(
            0,
            ColorSourceMode.values.length - 1,
          )],
      seedColorValue: prefs.getInt(_keySeedColor) ?? 0xFF3F51B5,
      backgroundImageBase64: prefs.getString(_keyBackgroundImage),
      backgroundPlacement:
          BackgroundPlacement.values[(prefs.getInt(_keyBackgroundPlacement) ??
                  BackgroundPlacement.drawingArea.index)
              .clamp(0, BackgroundPlacement.values.length - 1)],
      backgroundFit:
          BackgroundFit.values[(prefs.getInt(_keyBackgroundFit) ?? 0).clamp(
            0,
            BackgroundFit.values.length - 1,
          )],
      drawingBlur: (prefs.getDouble(_keyDrawingBlur) ?? 0.0).clamp(0.0, 32.0),
      drawingDim: (prefs.getDouble(_keyDrawingDim) ?? 0.0).clamp(0.0, 0.85),
      drawingOpacity: (prefs.getDouble(_keyDrawingOpacity) ?? 1.0).clamp(
        0.15,
        1.0,
      ),
      surroundingBlur: (prefs.getDouble(_keySurroundingBlur) ?? 0.0).clamp(
        0.0,
        32.0,
      ),
      surroundingDim: (prefs.getDouble(_keySurroundingDim) ?? 0.0).clamp(
        0.0,
        0.85,
      ),
      surroundingOpacity: (prefs.getDouble(_keySurroundingOpacity) ?? 1.0)
          .clamp(0.15, 1.0),
      canvasSurfaceMode:
          CanvasSurfaceMode.values[(prefs.getInt(_keyCanvasSurfaceMode) ?? 0)
              .clamp(0, CanvasSurfaceMode.values.length - 1)],
      canvasCustomColorValue: prefs.getInt(_keyCanvasCustomColor) ?? 0xFF1C1B1F,
      canvasGridStyle:
          CanvasGridStyle.values[(prefs.getInt(_keyCanvasGridStyle) ?? 0).clamp(
            0,
            CanvasGridStyle.values.length - 1,
          )],
      doubleTapAction:
          PencilGestureAction.values[(prefs.getInt(_keyDoubleTap) ?? 1).clamp(
            0,
            PencilGestureAction.values.length - 1,
          )],
      squeezeAction:
          PencilGestureAction.values[(prefs.getInt(_keySqueeze) ?? 2).clamp(
            0,
            PencilGestureAction.values.length - 1,
          )],
      transmitHover: prefs.getBool(_keyHover) ?? true,
      transmitTilt: prefs.getBool(_keyTilt) ?? true,
      transmitRoll: prefs.getBool(_keyRoll) ?? true,
      pressureCurve:
          PressureCurve.values[(prefs.getInt(_keyPressureCurve) ?? 0).clamp(
            0,
            PressureCurve.values.length - 1,
          )],
      fillDrawingArea: prefs.getBool(_keyFillArea) ?? false,
      showAreaOutline: prefs.getBool(_keyAreaOutline) ?? true,
      outlineWidth: (prefs.getDouble(_keyOutlineWidth) ?? 1.5).clamp(1.0, 4.0),
      showCursorReticle: prefs.getBool(_keyReticle) ?? true,
      reticleStyle:
          ReticleStyle.values[(prefs.getInt(_keyReticleStyle) ?? 0).clamp(
            0,
            ReticleStyle.values.length - 1,
          )],
      reticleSize:
          ReticleSize.values[(prefs.getInt(_keyReticleSize) ?? 1).clamp(
            0,
            ReticleSize.values.length - 1,
          )],
      reticleColorMode:
          ReticleColorMode.values[(prefs.getInt(_keyReticleColorMode) ?? 0)
              .clamp(0, ReticleColorMode.values.length - 1)],
      reticleCustomColorValue:
          prefs.getInt(_keyReticleCustomColor) ?? 0xFFFF3B30,
      reticleOpacity: (prefs.getDouble(_keyReticleOpacity) ?? 1.0).clamp(
        0.25,
        1.0,
      ),
      keepScreenAwake: prefs.getBool(_keyKeepAwake) ?? true,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyPort, port);
    await prefs.setBool(_keyAllowNetwork, allowNetwork);
    await prefs.setInt(_keyTheme, themePreference.index);
    await prefs.setBool(_keyFullscreen, fullscreen);
    await prefs.setBool(_keyShowAppTitle, showAppTitle);
    await prefs.setString(_keyAppTitle, appTitle);
    await prefs.setInt(_keyOuterSpacing, outerSpacing.index);
    await prefs.setDouble(_keyCornerRadius, cornerRadius);
    await prefs.setBool(_keyOledDark, oledDark);
    await prefs.setInt(_keySchemeVariant, schemeVariant.index);
    await prefs.setInt(_keyColorSource, colorSource.index);
    await prefs.setInt(_keySeedColor, seedColorValue);
    if (backgroundImageBase64 != null) {
      await prefs.setString(_keyBackgroundImage, backgroundImageBase64!);
    } else {
      await prefs.remove(_keyBackgroundImage);
    }
    await prefs.setInt(_keyBackgroundPlacement, backgroundPlacement.index);
    await prefs.setInt(_keyBackgroundFit, backgroundFit.index);
    await prefs.setDouble(_keyDrawingBlur, drawingBlur);
    await prefs.setDouble(_keyDrawingDim, drawingDim);
    await prefs.setDouble(_keyDrawingOpacity, drawingOpacity);
    await prefs.setDouble(_keySurroundingBlur, surroundingBlur);
    await prefs.setDouble(_keySurroundingDim, surroundingDim);
    await prefs.setDouble(_keySurroundingOpacity, surroundingOpacity);
    await prefs.setInt(_keyCanvasSurfaceMode, canvasSurfaceMode.index);
    await prefs.setInt(_keyCanvasCustomColor, canvasCustomColorValue);
    await prefs.setInt(_keyCanvasGridStyle, canvasGridStyle.index);
    await prefs.setInt(_keyDoubleTap, doubleTapAction.index);
    await prefs.setInt(_keySqueeze, squeezeAction.index);
    await prefs.setBool(_keyHover, transmitHover);
    await prefs.setBool(_keyTilt, transmitTilt);
    await prefs.setBool(_keyRoll, transmitRoll);
    await prefs.setInt(_keyPressureCurve, pressureCurve.index);
    await prefs.setBool(_keyFillArea, fillDrawingArea);
    await prefs.setBool(_keyAreaOutline, showAreaOutline);
    await prefs.setDouble(_keyOutlineWidth, outlineWidth);
    await prefs.setBool(_keyReticle, showCursorReticle);
    await prefs.setInt(_keyReticleStyle, reticleStyle.index);
    await prefs.setInt(_keyReticleSize, reticleSize.index);
    await prefs.setInt(_keyReticleColorMode, reticleColorMode.index);
    await prefs.setInt(_keyReticleCustomColor, reticleCustomColorValue);
    await prefs.setDouble(_keyReticleOpacity, reticleOpacity);
    await prefs.setBool(_keyKeepAwake, keepScreenAwake);
  }

  static const _keyPort = 'upad_port';
  static const _keyAllowNetwork = 'upad_allow_network';
  static const _keyTheme = 'upad_theme';
  static const _keyFullscreen = 'upad_fullscreen';
  static const _keyShowAppTitle = 'upad_show_app_title';
  static const _keyAppTitle = 'upad_app_title';
  static const _keyOuterSpacing = 'upad_outer_spacing';
  static const _keyCornerRadius = 'upad_corner_radius';
  static const _keyOledDark = 'upad_oled_dark';
  static const _keySchemeVariant = 'upad_scheme_variant';
  static const _keyColorSource = 'upad_color_source';
  static const _keySeedColor = 'upad_seed_color';
  static const _keyBackgroundImage = 'upad_background_image';
  static const _keyBackgroundPlacement = 'upad_background_placement';
  static const _keyBackgroundFit = 'upad_background_fit';
  static const _keyDrawingBlur = 'upad_drawing_blur';
  static const _keyDrawingDim = 'upad_drawing_dim';
  static const _keyDrawingOpacity = 'upad_drawing_opacity';
  static const _keySurroundingBlur = 'upad_surrounding_blur';
  static const _keySurroundingDim = 'upad_surrounding_dim';
  static const _keySurroundingOpacity = 'upad_surrounding_opacity';
  static const _keyCanvasSurfaceMode = 'upad_canvas_surface_mode';
  static const _keyCanvasCustomColor = 'upad_canvas_custom_color';
  static const _keyCanvasGridStyle = 'upad_canvas_grid_style';
  static const _keyDoubleTap = 'upad_double_tap';
  static const _keySqueeze = 'upad_squeeze';
  static const _keyHover = 'upad_hover';
  static const _keyTilt = 'upad_tilt';
  static const _keyRoll = 'upad_roll';
  static const _keyPressureCurve = 'upad_pressure_curve';
  static const _keyFillArea = 'upad_fill_area';
  static const _keyAreaOutline = 'upad_area_outline';
  static const _keyOutlineWidth = 'upad_outline_width';
  static const _keyReticle = 'upad_reticle';
  static const _keyReticleStyle = 'upad_reticle_style';
  static const _keyReticleSize = 'upad_reticle_size';
  static const _keyReticleColorMode = 'upad_reticle_color_mode';
  static const _keyReticleCustomColor = 'upad_reticle_custom_color';
  static const _keyReticleOpacity = 'upad_reticle_opacity';
  static const _keyKeepAwake = 'upad_keep_awake';
}
