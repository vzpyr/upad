import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/image_store.dart';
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

enum OutlineColorMode { subtle, outline, accent, tertiary, contrast, custom }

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

T _enumByIndex<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is int && raw >= 0 && raw < values.length) {
    return values[raw];
  }
  return fallback;
}

double _clampDouble(Object? raw, double fallback, double min, double max) {
  if (raw is num) {
    return raw.toDouble().clamp(min, max);
  }
  return fallback;
}

int _intOr(Object? raw, int fallback) => raw is int ? raw : fallback;

bool _boolOr(Object? raw, bool fallback) => raw is bool ? raw : fallback;

String _stringOr(Object? raw, String fallback) =>
    raw is String ? raw : fallback;

class UpadSettings {
  const UpadSettings({
    this.port = 49200,
    this.allowNetwork = false,
    this.themePreference = AppThemePreference.system,
    this.fullscreen = false,
    this.ignoreBottomSafeArea = false,
    this.deferSystemGestures = false,
    this.showAppTitle = true,
    this.appTitle = 'uPad',
    this.outerSpacing = OuterSpacing.standard,
    this.cornerRadius = 12.0,
    this.oledDark = false,
    this.schemeVariant = DynamicSchemeVariant.tonalSpot,
    this.colorSource = ColorSourceMode.preset,
    this.seedColorValue = 0xFF3F51B5,
    this.backgroundImageBytes,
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
    this.outlineColorMode = OutlineColorMode.subtle,
    this.outlineCustomColorValue = 0xFF3F51B5,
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
  final bool ignoreBottomSafeArea;
  final bool deferSystemGestures;
  final bool showAppTitle;
  final String appTitle;
  final OuterSpacing outerSpacing;
  final double cornerRadius;
  final bool oledDark;
  final DynamicSchemeVariant schemeVariant;
  final ColorSourceMode colorSource;
  final int seedColorValue;
  final Uint8List? backgroundImageBytes;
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
  final OutlineColorMode outlineColorMode;
  final int outlineCustomColorValue;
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
  Color get outlineCustomColor => Color(outlineCustomColorValue);
  Color get reticleCustomColor => Color(reticleCustomColorValue);

  double get outerSpacingValue => switch (outerSpacing) {
    OuterSpacing.compact => AppSpacing.sm,
    OuterSpacing.standard => AppSpacing.lg,
    OuterSpacing.spacious => AppSpacing.xl,
  };

  bool get hasBackgroundImage =>
      backgroundImageBytes != null && backgroundImageBytes!.isNotEmpty;

  bool get showsBackgroundInDrawingArea =>
      hasBackgroundImage &&
      (backgroundPlacement == BackgroundPlacement.drawingArea ||
          backgroundPlacement == BackgroundPlacement.both);

  bool get showsBackgroundInSurrounding =>
      hasBackgroundImage &&
      (backgroundPlacement == BackgroundPlacement.surrounding ||
          backgroundPlacement == BackgroundPlacement.both);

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
    bool? ignoreBottomSafeArea,
    bool? deferSystemGestures,
    bool? showAppTitle,
    String? appTitle,
    OuterSpacing? outerSpacing,
    double? cornerRadius,
    bool? oledDark,
    DynamicSchemeVariant? schemeVariant,
    ColorSourceMode? colorSource,
    int? seedColorValue,
    Uint8List? backgroundImageBytes,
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
    OutlineColorMode? outlineColorMode,
    int? outlineCustomColorValue,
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
      ignoreBottomSafeArea: ignoreBottomSafeArea ?? this.ignoreBottomSafeArea,
      deferSystemGestures: deferSystemGestures ?? this.deferSystemGestures,
      showAppTitle: showAppTitle ?? this.showAppTitle,
      appTitle: appTitle ?? this.appTitle,
      outerSpacing: outerSpacing ?? this.outerSpacing,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      oledDark: oledDark ?? this.oledDark,
      schemeVariant: schemeVariant ?? this.schemeVariant,
      colorSource: colorSource ?? this.colorSource,
      seedColorValue: seedColorValue ?? this.seedColorValue,
      backgroundImageBytes: clearBackgroundImage
          ? null
          : (backgroundImageBytes ?? this.backgroundImageBytes),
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
      outlineColorMode: outlineColorMode ?? this.outlineColorMode,
      outlineCustomColorValue:
          outlineCustomColorValue ?? this.outlineCustomColorValue,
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

  Map<String, Object?> toJson() => {
    'port': port,
    'allowNetwork': allowNetwork,
    'themePreference': themePreference.index,
    'fullscreen': fullscreen,
    'ignoreBottomSafeArea': ignoreBottomSafeArea,
    'deferSystemGestures': deferSystemGestures,
    'showAppTitle': showAppTitle,
    'appTitle': appTitle,
    'outerSpacing': outerSpacing.index,
    'cornerRadius': cornerRadius,
    'oledDark': oledDark,
    'schemeVariant': schemeVariant.index,
    'colorSource': colorSource.index,
    'seedColorValue': seedColorValue,
    'backgroundPlacement': backgroundPlacement.index,
    'backgroundFit': backgroundFit.index,
    'drawingBlur': drawingBlur,
    'drawingDim': drawingDim,
    'drawingOpacity': drawingOpacity,
    'surroundingBlur': surroundingBlur,
    'surroundingDim': surroundingDim,
    'surroundingOpacity': surroundingOpacity,
    'canvasSurfaceMode': canvasSurfaceMode.index,
    'canvasCustomColorValue': canvasCustomColorValue,
    'canvasGridStyle': canvasGridStyle.index,
    'doubleTapAction': doubleTapAction.index,
    'squeezeAction': squeezeAction.index,
    'transmitHover': transmitHover,
    'transmitTilt': transmitTilt,
    'transmitRoll': transmitRoll,
    'pressureCurve': pressureCurve.index,
    'fillDrawingArea': fillDrawingArea,
    'showAreaOutline': showAreaOutline,
    'outlineColorMode': outlineColorMode.index,
    'outlineCustomColorValue': outlineCustomColorValue,
    'outlineWidth': outlineWidth,
    'showCursorReticle': showCursorReticle,
    'reticleStyle': reticleStyle.index,
    'reticleSize': reticleSize.index,
    'reticleColorMode': reticleColorMode.index,
    'reticleCustomColorValue': reticleCustomColorValue,
    'reticleOpacity': reticleOpacity,
    'keepScreenAwake': keepScreenAwake,
  };

  factory UpadSettings.fromJson(
    Map<String, Object?> map, {
    Uint8List? backgroundImageBytes,
  }) {
    return UpadSettings(
      port: _intOr(map['port'], 49200).clamp(1024, 65535),
      allowNetwork: _boolOr(map['allowNetwork'], false),
      themePreference: _enumByIndex(
        AppThemePreference.values,
        map['themePreference'],
        AppThemePreference.system,
      ),
      fullscreen: _boolOr(map['fullscreen'], false),
      ignoreBottomSafeArea: _boolOr(map['ignoreBottomSafeArea'], false),
      deferSystemGestures: _boolOr(map['deferSystemGestures'], false),
      showAppTitle: _boolOr(map['showAppTitle'], true),
      appTitle: _stringOr(map['appTitle'], 'uPad'),
      outerSpacing: _enumByIndex(
        OuterSpacing.values,
        map['outerSpacing'],
        OuterSpacing.standard,
      ),
      cornerRadius: _clampDouble(map['cornerRadius'], 12.0, 0.0, 32.0),
      oledDark: _boolOr(map['oledDark'], false),
      schemeVariant: _enumByIndex(
        DynamicSchemeVariant.values,
        map['schemeVariant'],
        DynamicSchemeVariant.tonalSpot,
      ),
      colorSource: _enumByIndex(
        ColorSourceMode.values,
        map['colorSource'],
        ColorSourceMode.preset,
      ),
      seedColorValue: _intOr(map['seedColorValue'], 0xFF3F51B5),
      backgroundImageBytes: backgroundImageBytes,
      backgroundPlacement: _enumByIndex(
        BackgroundPlacement.values,
        map['backgroundPlacement'],
        BackgroundPlacement.drawingArea,
      ),
      backgroundFit: _enumByIndex(
        BackgroundFit.values,
        map['backgroundFit'],
        BackgroundFit.cover,
      ),
      drawingBlur: _clampDouble(map['drawingBlur'], 0.0, 0.0, 32.0),
      drawingDim: _clampDouble(map['drawingDim'], 0.0, 0.0, 0.85),
      drawingOpacity: _clampDouble(map['drawingOpacity'], 1.0, 0.15, 1.0),
      surroundingBlur: _clampDouble(map['surroundingBlur'], 0.0, 0.0, 32.0),
      surroundingDim: _clampDouble(map['surroundingDim'], 0.0, 0.0, 0.85),
      surroundingOpacity: _clampDouble(
        map['surroundingOpacity'],
        1.0,
        0.15,
        1.0,
      ),
      canvasSurfaceMode: _enumByIndex(
        CanvasSurfaceMode.values,
        map['canvasSurfaceMode'],
        CanvasSurfaceMode.theme,
      ),
      canvasCustomColorValue: _intOr(map['canvasCustomColorValue'], 0xFF1C1B1F),
      canvasGridStyle: _enumByIndex(
        CanvasGridStyle.values,
        map['canvasGridStyle'],
        CanvasGridStyle.none,
      ),
      doubleTapAction: _enumByIndex(
        PencilGestureAction.values,
        map['doubleTapAction'],
        PencilGestureAction.toggleEraser,
      ),
      squeezeAction: _enumByIndex(
        PencilGestureAction.values,
        map['squeezeAction'],
        PencilGestureAction.penButton1,
      ),
      transmitHover: _boolOr(map['transmitHover'], true),
      transmitTilt: _boolOr(map['transmitTilt'], true),
      transmitRoll: _boolOr(map['transmitRoll'], true),
      pressureCurve: _enumByIndex(
        PressureCurve.values,
        map['pressureCurve'],
        PressureCurve.linear,
      ),
      fillDrawingArea: _boolOr(map['fillDrawingArea'], false),
      showAreaOutline: _boolOr(map['showAreaOutline'], true),
      outlineColorMode: _enumByIndex(
        OutlineColorMode.values,
        map['outlineColorMode'],
        OutlineColorMode.subtle,
      ),
      outlineCustomColorValue: _intOr(
        map['outlineCustomColorValue'],
        0xFF3F51B5,
      ),
      outlineWidth: _clampDouble(map['outlineWidth'], 1.5, 1.0, 4.0),
      showCursorReticle: _boolOr(map['showCursorReticle'], true),
      reticleStyle: _enumByIndex(
        ReticleStyle.values,
        map['reticleStyle'],
        ReticleStyle.standard,
      ),
      reticleSize: _enumByIndex(
        ReticleSize.values,
        map['reticleSize'],
        ReticleSize.medium,
      ),
      reticleColorMode: _enumByIndex(
        ReticleColorMode.values,
        map['reticleColorMode'],
        ReticleColorMode.accent,
      ),
      reticleCustomColorValue: _intOr(
        map['reticleCustomColorValue'],
        0xFFFF3B30,
      ),
      reticleOpacity: _clampDouble(map['reticleOpacity'], 1.0, 0.25, 1.0),
      keepScreenAwake: _boolOr(map['keepScreenAwake'], true),
    );
  }

  static Future<void> _saveQueue = Future<void>.value();
  static Uint8List? _lastSavedImage;
  static bool _imageSynced = false;

  static Future<UpadSettings> load() async {
    final prefsFuture = SharedPreferences.getInstance();
    final imageFuture = loadBackgroundImage();
    final prefs = await prefsFuture;
    final imageBytes = await imageFuture;
    _lastSavedImage = imageBytes;
    _imageSynced = true;

    final raw = prefs.getString(_keySettingsJson);
    if (raw == null) {
      if (prefs.getKeys().isNotEmpty) {
        await prefs.clear();
      }
      return UpadSettings(backgroundImageBytes: imageBytes);
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) {
        return UpadSettings.fromJson(decoded, backgroundImageBytes: imageBytes);
      }
      if (decoded is Map) {
        return UpadSettings.fromJson(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
          backgroundImageBytes: imageBytes,
        );
      }
    } catch (_) {}
    return UpadSettings(backgroundImageBytes: imageBytes);
  }

  Future<void> save() {
    final snapshot = this;
    _saveQueue = _saveQueue.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_keySettingsJson, jsonEncode(snapshot.toJson()));
        if (!_imageSynced ||
            !identical(snapshot.backgroundImageBytes, _lastSavedImage)) {
          await saveBackgroundImage(snapshot.backgroundImageBytes);
          _lastSavedImage = snapshot.backgroundImageBytes;
          _imageSynced = true;
        }
      } catch (_) {}
    });
    return _saveQueue;
  }

  static const _keySettingsJson = 'upad_settings_json';
}
