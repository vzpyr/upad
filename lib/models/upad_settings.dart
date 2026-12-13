import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PencilGestureAction { disabled, toggleEraser, penButton1, penButton2 }

enum PressureCurve { linear, soft, firm }

enum AppThemePreference { system, light, dark }

class UpadSettings {
  const UpadSettings({
    this.port = 49200,
    this.allowNetwork = false,
    this.themePreference = AppThemePreference.system,
    this.fullscreen = false,
    this.doubleTapAction = PencilGestureAction.toggleEraser,
    this.squeezeAction = PencilGestureAction.penButton1,
    this.transmitHover = true,
    this.transmitTilt = true,
    this.transmitRoll = true,
    this.pressureCurve = PressureCurve.linear,
    this.fillDrawingArea = false,
    this.showAreaOutline = true,
    this.showCursorReticle = true,
    this.keepScreenAwake = true,
  });

  final int port;
  final bool allowNetwork;
  final AppThemePreference themePreference;
  final bool fullscreen;
  final PencilGestureAction doubleTapAction;
  final PencilGestureAction squeezeAction;
  final bool transmitHover;
  final bool transmitTilt;
  final bool transmitRoll;
  final PressureCurve pressureCurve;
  final bool fillDrawingArea;
  final bool showAreaOutline;
  final bool showCursorReticle;
  final bool keepScreenAwake;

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
    PencilGestureAction? doubleTapAction,
    PencilGestureAction? squeezeAction,
    bool? transmitHover,
    bool? transmitTilt,
    bool? transmitRoll,
    PressureCurve? pressureCurve,
    bool? fillDrawingArea,
    bool? showAreaOutline,
    bool? showCursorReticle,
    bool? keepScreenAwake,
  }) {
    return UpadSettings(
      port: port ?? this.port,
      allowNetwork: allowNetwork ?? this.allowNetwork,
      themePreference: themePreference ?? this.themePreference,
      fullscreen: fullscreen ?? this.fullscreen,
      doubleTapAction: doubleTapAction ?? this.doubleTapAction,
      squeezeAction: squeezeAction ?? this.squeezeAction,
      transmitHover: transmitHover ?? this.transmitHover,
      transmitTilt: transmitTilt ?? this.transmitTilt,
      transmitRoll: transmitRoll ?? this.transmitRoll,
      pressureCurve: pressureCurve ?? this.pressureCurve,
      fillDrawingArea: fillDrawingArea ?? this.fillDrawingArea,
      showAreaOutline: showAreaOutline ?? this.showAreaOutline,
      showCursorReticle: showCursorReticle ?? this.showCursorReticle,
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
      showCursorReticle: prefs.getBool(_keyReticle) ?? true,
      keepScreenAwake: prefs.getBool(_keyKeepAwake) ?? true,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyPort, port);
    await prefs.setBool(_keyAllowNetwork, allowNetwork);
    await prefs.setInt(_keyTheme, themePreference.index);
    await prefs.setBool(_keyFullscreen, fullscreen);
    await prefs.setInt(_keyDoubleTap, doubleTapAction.index);
    await prefs.setInt(_keySqueeze, squeezeAction.index);
    await prefs.setBool(_keyHover, transmitHover);
    await prefs.setBool(_keyTilt, transmitTilt);
    await prefs.setBool(_keyRoll, transmitRoll);
    await prefs.setInt(_keyPressureCurve, pressureCurve.index);
    await prefs.setBool(_keyFillArea, fillDrawingArea);
    await prefs.setBool(_keyAreaOutline, showAreaOutline);
    await prefs.setBool(_keyReticle, showCursorReticle);
    await prefs.setBool(_keyKeepAwake, keepScreenAwake);
  }

  static const _keyPort = 'upad_port';
  static const _keyAllowNetwork = 'upad_allow_network';
  static const _keyTheme = 'upad_theme';
  static const _keyFullscreen = 'upad_fullscreen';
  static const _keyDoubleTap = 'upad_double_tap';
  static const _keySqueeze = 'upad_squeeze';
  static const _keyHover = 'upad_hover';
  static const _keyTilt = 'upad_tilt';
  static const _keyRoll = 'upad_roll';
  static const _keyPressureCurve = 'upad_pressure_curve';
  static const _keyFillArea = 'upad_fill_area';
  static const _keyAreaOutline = 'upad_area_outline';
  static const _keyReticle = 'upad_reticle';
  static const _keyKeepAwake = 'upad_keep_awake';
}
