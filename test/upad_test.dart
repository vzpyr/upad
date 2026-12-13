import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:upad/main.dart';
import 'package:upad/models/upad_settings.dart';
import 'package:upad/protocol/upad_protocol.dart';
import 'package:upad/services/host_server.dart';

void main() {
  test('protocol encodes pencil report with exact length and fields', () {
    const report = PencilReportData(
      seq: 7,
      timestampUs: 9999,
      xNorm: 0.5,
      yNorm: 0.25,
      pressure: 0.75,
      tiltXDeg: -10.0,
      tiltYDeg: 20.0,
      hoverDistance: 0.4,
      rollDeg: 15.0,
      flags: UpadProtocol.flagInRange | UpadProtocol.flagTipContact,
    );
    final encoded = UpadProtocol.encodePencilReport(report);
    expect(encoded.length, UpadProtocol.headerLen + 42);

    final view = ByteData.sublistView(encoded);
    expect(view.getUint16(0, Endian.little), UpadProtocol.frameMagic);
    expect(view.getUint8(2), UpadProtocol.protocolVersion);
    expect(view.getUint8(3), UpadProtocol.kindPencilReport);
    expect(view.getUint16(4, Endian.little), 42);
    expect(view.getUint32(6, Endian.little), 7);
    expect(view.getUint16(46, Endian.little), 3);
  });

  test('frame decoder reassembles split pong and host status frames', () {
    final pongPayload = Uint8List(14);
    final pongView = ByteData.sublistView(pongPayload);
    pongView.setUint32(0, 12, Endian.little);
    pongView.setUint64(4, 500000, Endian.little);
    pongView.setUint8(12, 1);
    pongView.setUint8(13, 1);
    final pongFrame = UpadProtocol.encodeFrame(
      UpadProtocol.kindPong,
      pongPayload,
    );

    final hidraw = utf8.encode('/dev/hidraw2');
    final tablet = utf8.encode('Wacom PTH-860');
    final statusPayload = Uint8List(16 + hidraw.length + tablet.length);
    final statusView = ByteData.sublistView(statusPayload);
    statusView.setUint8(0, 1);
    statusView.setUint8(1, 1);
    statusView.setFloat32(2, 2.388889, Endian.little);
    statusView.setUint64(6, 1234, Endian.little);
    statusView.setUint8(14, hidraw.length);
    statusPayload.setRange(15, 15 + hidraw.length, hidraw);
    statusView.setUint8(15 + hidraw.length, tablet.length);
    statusPayload.setRange(
      16 + hidraw.length,
      16 + hidraw.length + tablet.length,
      tablet,
    );
    final statusFrame = UpadProtocol.encodeFrame(
      UpadProtocol.kindHostStatus,
      statusPayload,
    );

    final combined = Uint8List.fromList([...pongFrame, ...statusFrame]);
    final decoder = FrameDecoder();
    final firstHalf = decoder.addBytes(combined.sublist(0, 10));
    expect(firstHalf, isEmpty);

    final secondHalf = decoder.addBytes(combined.sublist(10));
    expect(secondHalf.length, 2);

    final pong = (secondHalf[0] as PongFrame).data;
    expect(pong.seq, 12);
    expect(pong.otdReady, isTrue);
    expect(pong.uhidActive, isTrue);

    final status = (secondHalf[1] as HostStatusFrame).data;
    expect(status.activeAspectRatio, closeTo(2.388889, 1e-5));
    expect(status.packetsForwarded, 1234);
    expect(status.hidrawPath, '/dev/hidraw2');
    expect(status.tabletName, 'Wacom PTH-860');
  });

  test('pressure curve transforms input accurately', () {
    const linear = UpadSettings(pressureCurve: PressureCurve.linear);
    const soft = UpadSettings(pressureCurve: PressureCurve.soft);
    const firm = UpadSettings(pressureCurve: PressureCurve.firm);

    expect(linear.applyPressureCurve(0.5), closeTo(0.5, 1e-6));
    expect(soft.applyPressureCurve(0.5), closeTo(0.75, 1e-6));
    expect(firm.applyPressureCurve(0.5), closeTo(0.25, 1e-6));
  });

  testWidgets('header, connection popup, settings popup, and palm rejection', (
    tester,
  ) async {
    await tester.pumpWidget(const UpadApp(autoStartServer: false));
    await tester.pump();

    expect(find.text('uPad'), findsOneWidget);
    expect(find.text('Starting'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);

    final buttonRect = tester.getRect(
      find.widgetWithText(FilledButton, 'Starting'),
    );
    final cardRect = tester.getRect(find.byType(Card));
    expect(buttonRect.left, closeTo(16.0, 0.01));
    expect(cardRect.left + 4.0, closeTo(buttonRect.left, 0.01));

    final canvasRect = tester.getRect(find.byType(Card));
    final touchGesture = await tester.startGesture(
      canvasRect.center,
      kind: PointerDeviceKind.touch,
    );
    await touchGesture.moveBy(const Offset(20, 20));
    await touchGesture.up();
    await tester.pump();

    await tester.tap(find.text('Starting'));
    await tester.pumpAndSettle();
    expect(find.text('Connection'), findsOneWidget);
    expect(find.text('No pencil input yet'), findsOneWidget);
    expect(find.text('Ping host'), findsOneWidget);
    expect(find.text('Send test pulse'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    final stylusGesture = await tester.startGesture(
      canvasRect.center,
      kind: PointerDeviceKind.stylus,
    );
    await stylusGesture.moveBy(const Offset(10, 10));
    await stylusGesture.up();
    await tester.pump();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Fullscreen'), findsOneWidget);
    expect(find.text('Fill drawing area'), findsOneWidget);
    expect(find.text('Show active area outline'), findsOneWidget);
    expect(find.text('Match tablet aspect ratio'), findsNothing);
    expect(find.text('Double-tap action'), findsOneWidget);
    expect(find.text('Squeeze action'), findsOneWidget);

    await tester.tap(find.text('Fullscreen'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reset defaults'));
    await tester.pumpAndSettle();
    expect(find.text('Reset settings?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
  });

  test(
    'host server accepts loopback client and streams pencil reports',
    () async {
      final server = HostServer(const UpadSettings(port: 0), 'Test iPad');
      await server.start();
      expect(server.phase, ConnectionPhase.listening);
      expect(server.listeningPort, greaterThan(0));

      final client = await Socket.connect(
        InternetAddress.loopbackIPv4,
        server.listeningPort,
      );
      final received = BytesBuilder(copy: false);
      client.listen(received.add);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(server.isConnected, isTrue);

      server.sendPencilReport(
        xNorm: 0.4,
        yNorm: 0.6,
        pressure: 0.8,
        tiltXDeg: 5.0,
        tiltYDeg: -5.0,
        hoverDistance: 0.0,
        rollDeg: 12.0,
        flags: UpadProtocol.flagInRange | UpadProtocol.flagTipContact,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final bytes = received.toBytes();
      expect(bytes.length, greaterThanOrEqualTo(UpadProtocol.headerLen * 2));
      expect(server.packetsSent, 1);

      await client.close();
      client.destroy();
      server.dispose();
    },
  );
}
