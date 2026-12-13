import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/upad_settings.dart';
import '../protocol/upad_protocol.dart';
import 'host_server_types.dart';

class HostServer extends ChangeNotifier {
  HostServer(this._settings, this._deviceName);

  UpadSettings _settings;
  String _deviceName;
  double _aspectRatio = 311.0 / 216.0;

  ServerSocket? _server;
  Socket? _client;
  StreamSubscription<Socket>? _serverSub;
  StreamSubscription<Uint8List>? _clientSub;
  final FrameDecoder _decoder = FrameDecoder();

  ConnectionPhase _phase = ConnectionPhase.starting;
  String? _errorMessage;
  HostStatusData? _hostStatus;
  int? _lastRttMs;
  int _packetsSent = 0;
  int _packetsInCurrentSecond = 0;
  int _packetsPerSecond = 0;
  int _seq = 0;
  int _pingSeq = 0;
  DateTime? _lastTestPulseAt;
  PencilReportData? _lastReport;
  Timer? _rateTimer;
  bool _disposed = false;
  final Stopwatch _clock = Stopwatch()..start();

  ConnectionPhase get phase => _phase;
  String? get errorMessage => _errorMessage;
  HostStatusData? get hostStatus => _hostStatus;
  int? get lastRttMs => _lastRttMs;
  int get packetsSent => _packetsSent;
  int get packetsPerSecond => _packetsPerSecond;
  DateTime? get lastTestPulseAt => _lastTestPulseAt;
  PencilReportData? get lastReport => _lastReport;
  int get listeningPort => _server?.port ?? _settings.port;
  bool get allowNetwork => _settings.allowNetwork;
  bool get isConnected =>
      _phase == ConnectionPhase.connected && _client != null;

  Future<void> start() async {
    if (_disposed) {
      return;
    }
    await _closeAll();
    _phase = ConnectionPhase.starting;
    _errorMessage = null;
    notifyListeners();

    _rateTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed) {
        return;
      }
      if (_packetsPerSecond != _packetsInCurrentSecond) {
        _packetsPerSecond = _packetsInCurrentSecond;
        _packetsInCurrentSecond = 0;
        notifyListeners();
      } else {
        _packetsInCurrentSecond = 0;
      }
    });

    try {
      final address = _settings.allowNetwork
          ? InternetAddress.anyIPv4
          : InternetAddress.loopbackIPv4;
      final server = await ServerSocket.bind(
        address,
        _settings.port,
        shared: true,
      );
      if (_disposed) {
        await server.close();
        return;
      }
      _server = server;
      _phase = ConnectionPhase.listening;
      _errorMessage = null;
      _serverSub = server.listen(
        _handleIncomingClient,
        onError: (Object error) {
          _errorMessage = error.toString();
          _phase = ConnectionPhase.error;
          notifyListeners();
        },
      );
      notifyListeners();
    } on SocketException catch (e) {
      _phase = ConnectionPhase.error;
      _errorMessage = e.message;
      notifyListeners();
    } catch (e) {
      _phase = ConnectionPhase.error;
      _errorMessage = e.toString();
      notifyListeners();
    }
  }

  Future<void> updateSettings(UpadSettings next) async {
    final needsRestart =
        next.port != _settings.port ||
        next.allowNetwork != _settings.allowNetwork;
    _settings = next;
    if (needsRestart) {
      await start();
    }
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
    await _closeClient();
    if (_server != null) {
      _phase = ConnectionPhase.listening;
    }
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
    final report = PencilReportData(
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
    _lastReport = report;

    final client = _client;
    if (client == null) {
      return;
    }
    try {
      client.add(UpadProtocol.encodePencilReport(report));
      _packetsSent++;
      _packetsInCurrentSecond++;
    } catch (_) {
      unawaited(disconnectClient());
    }
  }

  void sendPing() {
    final client = _client;
    if (client == null) {
      return;
    }
    try {
      client.add(
        UpadProtocol.encodePing(_pingSeq++, _clock.elapsedMicroseconds),
      );
    } catch (_) {
      unawaited(disconnectClient());
    }
  }

  void sendTestPulse() {
    final client = _client;
    if (client == null) {
      return;
    }
    try {
      _lastTestPulseAt = DateTime.now();
      client.add(UpadProtocol.encodeTestPulse(mode: 1));
      notifyListeners();
    } catch (_) {
      unawaited(disconnectClient());
    }
  }

  void _handleIncomingClient(Socket socket) {
    unawaited(_attachClient(socket));
  }

  Future<void> _attachClient(Socket socket) async {
    await _closeClient();
    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
    } catch (_) {}

    _client = socket;
    _hostStatus = null;
    _lastRttMs = null;
    _phase = ConnectionPhase.connected;
    _errorMessage = null;

    try {
      socket.add(
        UpadProtocol.encodeHello(
          aspectRatio: _aspectRatio,
          deviceName: _deviceName,
        ),
      );
      socket.add(
        UpadProtocol.encodePing(_pingSeq++, _clock.elapsedMicroseconds),
      );
    } catch (_) {
      await disconnectClient();
      return;
    }

    _clientSub = socket.listen(
      _onClientBytes,
      onError: (_) {
        unawaited(disconnectClient());
      },
      onDone: () {
        unawaited(disconnectClient());
      },
    );
    notifyListeners();
  }

  void _onClientBytes(Uint8List chunk) {
    final frames = _decoder.addBytes(chunk);
    if (frames.isEmpty) {
      return;
    }
    var updated = false;
    for (final frame in frames) {
      switch (frame) {
        case PongFrame(:final data):
          final rttUs = _clock.elapsedMicroseconds - data.clientTimeUs;
          if (rttUs >= 0) {
            _lastRttMs = (rttUs / 1000.0).round();
          }
          updated = true;
        case HostStatusFrame(:final data):
          _hostStatus = data;
          updated = true;
      }
    }
    if (updated) {
      notifyListeners();
    }
  }

  Future<void> _closeClient() async {
    await _clientSub?.cancel();
    _clientSub = null;
    final client = _client;
    _client = null;
    _hostStatus = null;
    _lastRttMs = null;
    if (client != null) {
      try {
        await client.close();
      } catch (_) {}
      client.destroy();
    }
  }

  Future<void> _closeAll() async {
    _rateTimer?.cancel();
    _rateTimer = null;
    await _closeClient();
    await _serverSub?.cancel();
    _serverSub = null;
    final server = _server;
    _server = null;
    if (server != null) {
      try {
        await server.close();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_closeAll());
    super.dispose();
  }
}
