import 'dart:convert';
import 'dart:typed_data';

abstract final class UpadProtocol {
  static const int frameMagic = 0x5055;
  static const int protocolVersion = 1;
  static const int headerLen = 6;
  static const int maxPayloadLen = 4096;

  static const int kindHello = 0x01;
  static const int kindPencilReport = 0x02;
  static const int kindPing = 0x03;
  static const int kindPong = 0x04;
  static const int kindTestPulse = 0x05;
  static const int kindHostStatus = 0x06;

  static const int flagInRange = 1 << 0;
  static const int flagTipContact = 1 << 1;
  static const int flagEraser = 1 << 2;
  static const int flagPenButton1 = 1 << 3;
  static const int flagPenButton2 = 1 << 4;

  static const int capAll = 0x3F;

  static Uint8List encodeFrame(int kind, Uint8List payload) {
    final buffer = Uint8List(headerLen + payload.length);
    final view = ByteData.sublistView(buffer);
    view.setUint16(0, frameMagic, Endian.little);
    view.setUint8(2, protocolVersion);
    view.setUint8(3, kind);
    view.setUint16(4, payload.length, Endian.little);
    buffer.setRange(headerLen, buffer.length, payload);
    return buffer;
  }

  static Uint8List encodeHello({
    required double aspectRatio,
    required String deviceName,
    int capabilities = capAll,
  }) {
    final nameBytes = utf8.encode(deviceName);
    final nameLen = nameBytes.length > 255 ? 255 : nameBytes.length;
    final payload = Uint8List(8 + nameLen);
    final view = ByteData.sublistView(payload);
    view.setUint8(0, protocolVersion);
    view.setUint16(1, capabilities, Endian.little);
    view.setFloat32(3, aspectRatio, Endian.little);
    view.setUint8(7, nameLen);
    payload.setRange(8, 8 + nameLen, nameBytes, 0);
    return encodeFrame(kindHello, payload);
  }

  static Uint8List encodePencilReport(PencilReportData report) {
    final payload = Uint8List(42);
    final view = ByteData.sublistView(payload);
    view.setUint32(0, report.seq, Endian.little);
    view.setUint64(4, report.timestampUs, Endian.little);
    view.setFloat32(12, report.xNorm, Endian.little);
    view.setFloat32(16, report.yNorm, Endian.little);
    view.setFloat32(20, report.pressure, Endian.little);
    view.setFloat32(24, report.tiltXDeg, Endian.little);
    view.setFloat32(28, report.tiltYDeg, Endian.little);
    view.setFloat32(32, report.hoverDistance, Endian.little);
    view.setFloat32(36, report.rollDeg, Endian.little);
    view.setUint16(40, report.flags, Endian.little);
    return encodeFrame(kindPencilReport, payload);
  }

  static Uint8List encodePing(int seq, int clientTimeUs) {
    final payload = Uint8List(12);
    final view = ByteData.sublistView(payload);
    view.setUint32(0, seq, Endian.little);
    view.setUint64(4, clientTimeUs, Endian.little);
    return encodeFrame(kindPing, payload);
  }

  static Uint8List encodeTestPulse({int mode = 1}) {
    final payload = Uint8List(1)..[0] = mode;
    return encodeFrame(kindTestPulse, payload);
  }
}

class PencilReportData {
  const PencilReportData({
    required this.seq,
    required this.timestampUs,
    required this.xNorm,
    required this.yNorm,
    required this.pressure,
    required this.tiltXDeg,
    required this.tiltYDeg,
    required this.hoverDistance,
    required this.rollDeg,
    required this.flags,
  });

  final int seq;
  final int timestampUs;
  final double xNorm;
  final double yNorm;
  final double pressure;
  final double tiltXDeg;
  final double tiltYDeg;
  final double hoverDistance;
  final double rollDeg;
  final int flags;

  bool get inRange => (flags & UpadProtocol.flagInRange) != 0;
  bool get tipContact => (flags & UpadProtocol.flagTipContact) != 0;
  bool get eraser => (flags & UpadProtocol.flagEraser) != 0;
  bool get penButton1 => (flags & UpadProtocol.flagPenButton1) != 0;
  bool get penButton2 => (flags & UpadProtocol.flagPenButton2) != 0;
}

class PongData {
  const PongData({
    required this.seq,
    required this.clientTimeUs,
    required this.otdReady,
    required this.uhidActive,
  });

  final int seq;
  final int clientTimeUs;
  final bool otdReady;
  final bool uhidActive;
}

class HostStatusData {
  const HostStatusData({
    required this.uhidActive,
    required this.otdDetected,
    required this.activeAspectRatio,
    required this.packetsForwarded,
    required this.hidrawPath,
    required this.tabletName,
  });

  final bool uhidActive;
  final bool otdDetected;
  final double activeAspectRatio;
  final int packetsForwarded;
  final String hidrawPath;
  final String tabletName;
}

sealed class DecodedHostFrame {
  const DecodedHostFrame();
}

class PongFrame extends DecodedHostFrame {
  const PongFrame(this.data);
  final PongData data;
}

class HostStatusFrame extends DecodedHostFrame {
  const HostStatusFrame(this.data);
  final HostStatusData data;
}

class FrameDecoder {
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  List<DecodedHostFrame> addBytes(Uint8List chunk) {
    _buffer.add(chunk);
    final frames = <DecodedHostFrame>[];

    while (true) {
      final bytes = _buffer.toBytes();
      if (bytes.length < UpadProtocol.headerLen) {
        break;
      }
      final view = ByteData.sublistView(bytes);
      final magic = view.getUint16(0, Endian.little);
      if (magic != UpadProtocol.frameMagic) {
        _buffer.clear();
        if (bytes.length > 1) {
          _buffer.add(bytes.sublist(1));
        }
        continue;
      }
      final version = view.getUint8(2);
      final kind = view.getUint8(3);
      final payloadLen = view.getUint16(4, Endian.little);
      if (version != UpadProtocol.protocolVersion ||
          payloadLen > UpadProtocol.maxPayloadLen) {
        _buffer.clear();
        break;
      }
      final totalLen = UpadProtocol.headerLen + payloadLen;
      if (bytes.length < totalLen) {
        break;
      }

      final payload = Uint8List.sublistView(
        bytes,
        UpadProtocol.headerLen,
        totalLen,
      );
      final frame = _decodePayload(kind, payload);
      if (frame != null) {
        frames.add(frame);
      }

      _buffer.clear();
      if (bytes.length > totalLen) {
        _buffer.add(bytes.sublist(totalLen));
      }
    }

    return frames;
  }

  DecodedHostFrame? _decodePayload(int kind, Uint8List payload) {
    final view = ByteData.sublistView(payload);
    switch (kind) {
      case UpadProtocol.kindPong:
        if (payload.length < 14) {
          return null;
        }
        return PongFrame(
          PongData(
            seq: view.getUint32(0, Endian.little),
            clientTimeUs: view.getUint64(4, Endian.little),
            otdReady: view.getUint8(12) != 0,
            uhidActive: view.getUint8(13) != 0,
          ),
        );
      case UpadProtocol.kindHostStatus:
        if (payload.length < 16) {
          return null;
        }
        final uhidActive = view.getUint8(0) != 0;
        final otdDetected = view.getUint8(1) != 0;
        final activeAspectRatio = view.getFloat32(2, Endian.little);
        final packetsForwarded = view.getUint64(6, Endian.little);
        final hidrawLen = view.getUint8(14);
        final offset = 15 + hidrawLen;
        if (payload.length <= offset) {
          return null;
        }
        final hidrawPath = utf8.decode(
          payload.sublist(15, offset),
          allowMalformed: true,
        );
        final tabletLen = view.getUint8(offset);
        if (payload.length < offset + 1 + tabletLen) {
          return null;
        }
        final tabletName = utf8.decode(
          payload.sublist(offset + 1, offset + 1 + tabletLen),
          allowMalformed: true,
        );
        return HostStatusFrame(
          HostStatusData(
            uhidActive: uhidActive,
            otdDetected: otdDetected,
            activeAspectRatio: activeAspectRatio,
            packetsForwarded: packetsForwarded,
            hidrawPath: hidrawPath,
            tabletName: tabletName,
          ),
        );
      default:
        return null;
    }
  }
}
