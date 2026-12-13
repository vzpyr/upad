import 'package:flutter/foundation.dart';

import '../models/upad_settings.dart';
import '../protocol/upad_protocol.dart';
import 'host_server_types.dart';

class HostServer extends ChangeNotifier {
  HostServer(this._settings, this._deviceName);

  UpadSettings _settings;
  String _deviceName;
  double _aspectRatio = 311.0 / 216.0;

  ConnectionPhase _phase = ConnectionPhase.listening;
  int _packetsSent = 0;
  int _seq = 0;
  DateTime? _lastTestPulseAt;
  PencilReportData? _lastReport;
  final Stopwatch _clock = Stopwatch()..start();

  ConnectionPhase get phase => _phase;
  String? get errorMessage => null;
  HostStatusData? get hostStatus => null;
  int? get lastRttMs => null;
  int get packetsSent => _packetsSent;
  int get packetsPerSecond => 0;
  DateTime? get lastTestPulseAt => _lastTestPulseAt;
  PencilReportData? get lastReport => _lastReport;
  int get listeningPort => _settings.port;
  bool get allowNetwork => _settings.allowNetwork;
  bool get isConnected => false;
  String get deviceName => _deviceName;
  double get aspectRatio => _aspectRatio;

  Future<void> start() async {
    _phase = ConnectionPhase.listening;
    notifyListeners();
  }

  Future<void> updateSettings(UpadSettings next) async {
    _settings = next;
    notifyListeners();
  }

  void updateDeviceMetadata({
    required String deviceName,
    required double aspectRatio,
  }) {
    _deviceName = deviceName;
    _aspectRatio = aspectRatio;
  }

  Future<void> restart() => start();

  Future<void> disconnectClient() async {
    _phase = ConnectionPhase.listening;
    notifyListeners();
  }

  void sendPencilReport({
    required double xNorm,
    required double yNorm,
    required double pressure,
    required double tiltXDeg,
    required double tiltYDeg,
    required double hoverDistance,
    required double rollDeg,
    required int flags,
  }) {
    _lastReport = PencilReportData(
      seq: _seq++,
      timestampUs: _clock.elapsedMicroseconds,
      xNorm: xNorm.clamp(0.0, 1.0),
      yNorm: yNorm.clamp(0.0, 1.0),
      pressure: pressure.clamp(0.0, 1.0),
      tiltXDeg: _settings.transmitTilt ? tiltXDeg.clamp(-90.0, 90.0) : 0.0,
      tiltYDeg: _settings.transmitTilt ? tiltYDeg.clamp(-90.0, 90.0) : 0.0,
      hoverDistance: _settings.transmitHover
          ? hoverDistance.clamp(0.0, 1.0)
          : 0.0,
      rollDeg: _settings.transmitRoll ? rollDeg.clamp(-180.0, 180.0) : 0.0,
      flags: flags,
    );
    _packetsSent++;
  }

  void sendPing() {}

  void sendTestPulse() {
    _lastTestPulseAt = DateTime.now();
    notifyListeners();
  }
}
