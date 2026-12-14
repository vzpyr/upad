import 'dart:async';

import 'package:flutter/services.dart';

class DeviceHardwareInfo {
  const DeviceHardwareInfo({
    required this.name,
    required this.model,
    required this.systemVersion,
    required this.supportsHover,
    required this.supportsPencilPro,
  });

  final String name;
  final String model;
  final String systemVersion;
  final bool supportsHover;
  final bool supportsPencilPro;
}

sealed class NativePencilEvent {
  const NativePencilEvent();
}

class PencilDoubleTapEvent extends NativePencilEvent {
  const PencilDoubleTapEvent(this.preferredAction);
  final int preferredAction;
}

class PencilSqueezeEvent extends NativePencilEvent {
  const PencilSqueezeEvent({required this.phase, this.rollDeg, this.zOffset});

  final String phase;
  final double? rollDeg;
  final double? zOffset;
}

class PencilPoseEvent extends NativePencilEvent {
  const PencilPoseEvent({
    required this.rollDeg,
    required this.zOffset,
    required this.inRange,
  });

  final double rollDeg;
  final double zOffset;
  final bool inRange;
}

class PencilBridge {
  static const _methodChannel = MethodChannel('dev.upad/pencil_info');
  static const _eventChannel = EventChannel('dev.upad/pencil_events');

  Future<DeviceHardwareInfo> getDeviceInfo() async {
    try {
      final raw = await _methodChannel.invokeMapMethod<String, dynamic>(
        'getDeviceInfo',
      );
      if (raw == null) {
        return _fallbackInfo();
      }
      return DeviceHardwareInfo(
        name: (raw['name'] as String?) ?? 'iPad',
        model: (raw['model'] as String?) ?? 'iPadOS',
        systemVersion: (raw['systemVersion'] as String?) ?? '',
        supportsHover: (raw['supportsHover'] as bool?) ?? false,
        supportsPencilPro: (raw['supportsPencilPro'] as bool?) ?? false,
      );
    } on MissingPluginException {
      return _fallbackInfo();
    } on PlatformException {
      return _fallbackInfo();
    }
  }

  Future<void> setKeepScreenAwake(bool enabled) async {
    try {
      await _methodChannel.invokeMethod<void>('setKeepScreenAwake', enabled);
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  Future<void> setSystemUiOptions({
    required bool fullscreen,
    required bool deferSystemGestures,
  }) async {
    try {
      await _methodChannel.invokeMethod<void>('setSystemUiOptions', {
        'fullscreen': fullscreen,
        'deferSystemGestures': deferSystemGestures,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  Stream<NativePencilEvent> events() {
    return _eventChannel
        .receiveBroadcastStream()
        .map((raw) {
          if (raw is! Map) {
            return null;
          }
          final type = raw['type'] as String?;
          switch (type) {
            case 'doubleTap':
              final pref = (raw['preferredAction'] as num?)?.toInt() ?? 0;
              return PencilDoubleTapEvent(pref);
            case 'squeeze':
              final phase = (raw['phase'] as String?) ?? 'ended';
              final rollDeg = (raw['rollDeg'] as num?)?.toDouble();
              final zOffset = (raw['zOffset'] as num?)?.toDouble();
              return PencilSqueezeEvent(
                phase: phase,
                rollDeg: rollDeg,
                zOffset: zOffset,
              );
            case 'pose':
              final rollDeg = (raw['rollDeg'] as num?)?.toDouble() ?? 0.0;
              final zOffset = (raw['zOffset'] as num?)?.toDouble() ?? 0.0;
              final inRange = (raw['inRange'] as bool?) ?? false;
              return PencilPoseEvent(
                rollDeg: rollDeg,
                zOffset: zOffset,
                inRange: inRange,
              );
            default:
              return null;
          }
        })
        .where((event) => event != null)
        .cast<NativePencilEvent>();
  }

  DeviceHardwareInfo _fallbackInfo() {
    return const DeviceHardwareInfo(
      name: 'iPad',
      model: 'iPadOS',
      systemVersion: '',
      supportsHover: false,
      supportsPencilPro: false,
    );
  }
}
