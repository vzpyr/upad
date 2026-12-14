import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upad/main.dart';
import 'package:upad/models/upad_settings.dart';
import 'package:upad/protocol/upad_protocol.dart';
import 'package:upad/services/host_server.dart';
import 'package:upad/services/image_store_io.dart';
import 'package:upad/theme/theme_builder.dart';
import 'package:upad/widgets/background_layer.dart';
import 'package:upad/widgets/color_picker_dialog.dart';
import 'package:upad/widgets/drawing_area.dart';
import 'package:upad/widgets/settings_previews.dart';
import 'package:upad/widgets/viewport_aligned.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tempDir = Directory.systemTemp.createTempSync('upad_test_');
    setImageStoreDirectoryForTest(tempDir);
  });

  tearDown(() {
    setImageStoreDirectoryForTest(null);
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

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
    await tester.pumpWidget(
      const UpadApp(autoStartServer: false, persistSettings: false),
    );
    await tester.pump();

    expect(find.text('uPad'), findsOneWidget);
    expect(find.text('Starting'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);

    final buttonRect = tester.getRect(
      find.widgetWithText(FilledButton, 'Starting'),
    );
    final settingsRect = tester.getRect(find.byTooltip('Settings'));
    final drawingRect = tester.getRect(find.byType(DrawingArea));
    final scaffoldRect = tester.getRect(find.byType(Scaffold));
    expect(buttonRect.left, closeTo(16.0, 0.01));
    expect(drawingRect.left, closeTo(16.0, 0.01));
    expect(scaffoldRect.right - drawingRect.right, closeTo(16.0, 0.01));
    expect(scaffoldRect.bottom - drawingRect.bottom, closeTo(16.0, 0.01));
    expect(settingsRect.right, lessThanOrEqualTo(scaffoldRect.right - 12.0));

    final touchGesture = await tester.startGesture(
      drawingRect.center,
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
      drawingRect.center,
      kind: PointerDeviceKind.stylus,
    );
    await stylusGesture.moveBy(const Offset(10, 10));
    await stylusGesture.up();
    await tester.pump();

    final titleStyle = Theme.of(tester.element(find.text('uPad')))
        .textTheme
        .titleLarge;
    expect(titleStyle?.fontFamily, 'Google Sans');

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('OLED dark'), findsOneWidget);
    expect(find.text('Color engine'), findsOneWidget);

    await tester.tap(find.text('Backdrop').first);
    await tester.pumpAndSettle();
    expect(find.text('Fullscreen'), findsOneWidget);
    expect(find.text('Show title'), findsOneWidget);
    expect(find.text('Outer spacing'), findsOneWidget);
    await tester.ensureVisible(find.text('Fullscreen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fullscreen'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Header label'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'uPad'),
      'Studio Pad',
    );
    await tester.pumpAndSettle();
    expect(find.text('Studio Pad'), findsNWidgets(2));

    await tester.ensureVisible(find.text('Show title'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show title'));
    await tester.pumpAndSettle();
    expect(find.text('Studio Pad'), findsNothing);

    await tester.tap(find.text('Canvas'));
    await tester.pumpAndSettle();
    expect(find.text('Fill drawing area'), findsOneWidget);
    expect(find.text('Show active area outline'), findsOneWidget);
    expect(find.text('Match tablet aspect ratio'), findsNothing);

    await tester.tap(find.text('Input'));
    await tester.pumpAndSettle();
    expect(find.text('Double-tap action'), findsOneWidget);
    expect(find.text('Squeeze action'), findsOneWidget);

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

  test('theme builder applies oled dark surfaces and scheme variants', () {
    const monochromeOled = UpadSettings(
      schemeVariant: DynamicSchemeVariant.monochrome,
      oledDark: true,
    );
    final schemes = buildSeedSchemes(monochromeOled);
    expect(schemes.dark.surface, Colors.black);
    expect(schemes.dark.surfaceContainerLowest, Colors.black);
    expect(schemes.light.surface, isNot(Colors.black));

    final vibrantSchemes = buildSeedSchemes(
      const UpadSettings(
        schemeVariant: DynamicSchemeVariant.vibrant,
        seedColorValue: 0xFF009688,
        oledDark: false,
      ),
    );
    expect(vibrantSchemes.dark.surface, isNot(Colors.black));
    expect(vibrantSchemes.light.primary, isNot(schemes.light.primary));
  });

  testWidgets('color picker dialog parses hex input and returns chosen color', (
    tester,
  ) async {
    Color? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  picked = await showDialog<Color>(
                    context: context,
                    builder: (_) => const ColorPickerDialog(
                      title: 'Choose custom color',
                      initialColor: Color(0xFF3F51B5),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '#112233');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(picked?.toARGB32(), 0xFF112233);
  });

  testWidgets('background placement and reticle customization render cleanly', (
    tester,
  ) async {
    const samplePngBase64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
    final settings = UpadSettings(
      themePreference: AppThemePreference.dark,
      fullscreen: true,
      ignoreBottomSafeArea: true,
      deferSystemGestures: true,
      showAppTitle: false,
      outerSpacing: OuterSpacing.compact,
      cornerRadius: 24.0,
      oledDark: true,
      schemeVariant: DynamicSchemeVariant.expressive,
      colorSource: ColorSourceMode.backdrop,
      backgroundImageBytes: base64Decode(samplePngBase64),
      backgroundPlacement: BackgroundPlacement.both,
      drawingBlur: 6.0,
      drawingDim: 0.4,
      drawingOpacity: 0.85,
      surroundingBlur: 16.0,
      surroundingDim: 0.25,
      surroundingOpacity: 0.9,
      canvasSurfaceMode: CanvasSurfaceMode.tinted,
      canvasGridStyle: CanvasGridStyle.dots,
      outlineColorMode: OutlineColorMode.accent,
      outlineWidth: 2.5,
      reticleStyle: ReticleStyle.laserPointer,
      reticleSize: ReticleSize.large,
      reticleColorMode: ReticleColorMode.custom,
      reticleCustomColorValue: 0xFFE91E63,
      reticleOpacity: 0.8,
    );

    await tester.pumpWidget(
      UpadApp(
        initialSettings: settings,
        autoStartServer: false,
        persistSettings: false,
      ),
    );
    await tester.pump();

    expect(find.text('uPad'), findsNothing);
    expect(find.byType(BackgroundLayer), findsNWidgets(2));
    expect(find.byType(ViewportAligned), findsOneWidget);

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, Colors.transparent);

    final canvasRect = tester.getRect(find.byType(DrawingArea));
    final scaffoldRect = tester.getRect(find.byType(Scaffold));
    expect(canvasRect.left, closeTo(8.0, 0.01));
    expect(scaffoldRect.right - canvasRect.right, closeTo(8.0, 0.01));
    expect(scaffoldRect.bottom - canvasRect.bottom, closeTo(8.0, 0.01));

    final stylus = await tester.startGesture(
      canvasRect.center,
      kind: PointerDeviceKind.stylus,
    );
    await stylus.moveBy(const Offset(12, 8));
    await stylus.up();
    await tester.pump();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Backdrop colors'), findsOneWidget);

    await tester.tap(find.text('Backdrop').first);
    await tester.pumpAndSettle();
    expect(find.byType(BackgroundPreviewCard), findsOneWidget);
    expect(find.text('Ignore bottom safe area'), findsOneWidget);
    expect(find.text('Require double swipe to exit'), findsOneWidget);
    expect(find.text('Drawing area image'), findsOneWidget);
    expect(find.text('Surrounding area image'), findsOneWidget);

    await tester.tap(find.text('Canvas'));
    await tester.pumpAndSettle();
    expect(find.byType(ReticlePreviewCard), findsOneWidget);
    await tester.ensureVisible(find.text('Outline color'));
    await tester.pumpAndSettle();
    expect(find.text('Outline color'), findsOneWidget);
    await tester.ensureVisible(find.text('Reticle style'));
    await tester.pumpAndSettle();
    expect(find.text('Reticle style'), findsOneWidget);

    await tester.ensureVisible(find.byType(ReticlePreviewCard));
    await tester.pumpAndSettle();
    expect(find.text('Hover'), findsOneWidget);
    expect(find.text('Press'), findsOneWidget);

    final previewRect = tester.getRect(find.byType(ReticlePreviewCard));
    final previewTouch = await tester.startGesture(
      previewRect.center,
      kind: PointerDeviceKind.stylus,
    );
    await tester.pump();
    expect(find.text('Pressing'), findsOneWidget);
    await previewTouch.up();
    await tester.pump();
    expect(find.text('Hover'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
  });

  test('settings and background image persist atomically across reloads', () async {
    const samplePngBase64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
    final imageBytes = base64Decode(samplePngBase64);
    final saved = UpadSettings(
      fullscreen: true,
      ignoreBottomSafeArea: true,
      deferSystemGestures: true,
      appTitle: 'Sketch',
      backgroundImageBytes: imageBytes,
      backgroundPlacement: BackgroundPlacement.both,
      outlineColorMode: OutlineColorMode.custom,
      outlineCustomColorValue: 0xFF00BCD4,
      oledDark: true,
    );
    await saved.save();

    final restored = await UpadSettings.load();
    expect(restored.fullscreen, isTrue);
    expect(restored.ignoreBottomSafeArea, isTrue);
    expect(restored.deferSystemGestures, isTrue);
    expect(restored.appTitle, 'Sketch');
    expect(restored.backgroundImageBytes, imageBytes);
    expect(restored.backgroundPlacement, BackgroundPlacement.both);
    expect(restored.outlineColorMode, OutlineColorMode.custom);
    expect(restored.outlineCustomColorValue, 0xFF00BCD4);
    expect(restored.oledDark, isTrue);
  });

  testWidgets('ignore bottom safe area removes bottom padding when enabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(
          size: Size(800, 600),
          padding: EdgeInsets.only(bottom: 24),
        ),
        child: UpadApp(
          key: ValueKey('safe-on'),
          initialSettings: UpadSettings(ignoreBottomSafeArea: false),
          autoStartServer: false,
        ),
      ),
    );
    await tester.pump();
    final safeRect = tester.getRect(find.byType(DrawingArea));
    expect(600.0 - safeRect.bottom, closeTo(40.0, 0.01));

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(
          size: Size(800, 600),
          padding: EdgeInsets.only(bottom: 24),
        ),
        child: UpadApp(
          key: ValueKey('safe-off'),
          initialSettings: UpadSettings(ignoreBottomSafeArea: true),
          autoStartServer: false,
        ),
      ),
    );
    await tester.pump();
    final fullBottomRect = tester.getRect(find.byType(DrawingArea));
    expect(600.0 - fullBottomRect.bottom, closeTo(16.0, 0.01));
  });
}
