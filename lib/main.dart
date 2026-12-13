import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models/upad_settings.dart';
import 'services/host_server.dart';
import 'services/pencil_bridge.dart';
import 'theme/app_tokens.dart';
import 'widgets/connection_dialog.dart';
import 'widgets/drawing_area.dart';
import 'widgets/settings_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await UpadSettings.load();
  runApp(UpadApp(initialSettings: settings));
}

class UpadApp extends StatefulWidget {
  const UpadApp({
    super.key,
    this.initialSettings = const UpadSettings(),
    this.autoStartServer = true,
  });

  final UpadSettings initialSettings;
  final bool autoStartServer;

  @override
  State<UpadApp> createState() => _UpadAppState();
}

class _UpadAppState extends State<UpadApp> {
  late UpadSettings _settings;
  late final PencilBridge _bridge;
  late final HostServer _server;
  late final PencilLiveState _liveState;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _bridge = PencilBridge();
    _liveState = PencilLiveState();
    _server = HostServer(_settings, 'iPad');
    if (widget.autoStartServer) {
      unawaited(_initServices());
    }
  }

  Future<void> _initServices() async {
    await _applySystemUi(_settings.fullscreen);
    final info = await _bridge.getDeviceInfo();
    _server.updateDeviceMetadata(
      deviceName: info.name,
      aspectRatio: 311.0 / 216.0,
    );
    await _bridge.setKeepScreenAwake(_settings.keepScreenAwake);
    await _server.start();
  }

  Future<void> _applySystemUi(bool fullscreen) {
    return SystemChrome.setEnabledSystemUIMode(
      fullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  void _updateSettings(UpadSettings next) {
    setState(() {
      _settings = next;
    });
    unawaited(next.save());
    unawaited(_server.updateSettings(next));
    unawaited(_bridge.setKeepScreenAwake(next.keepScreenAwake));
    unawaited(_applySystemUi(next.fullscreen));
  }

  @override
  void dispose() {
    _server.dispose();
    _liveState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lightScheme = ColorScheme.fromSeed(
      seedColor: Colors.indigo,
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: Colors.indigo,
      brightness: Brightness.dark,
    );

    return MaterialApp(
      title: 'uPad',
      debugShowCheckedModeBanner: false,
      themeMode: _settings.themeMode,
      theme: ThemeData(useMaterial3: true, colorScheme: lightScheme),
      darkTheme: ThemeData(useMaterial3: true, colorScheme: darkScheme),
      home: UpadHomePage(
        settings: _settings,
        server: _server,
        bridge: _bridge,
        liveState: _liveState,
        onSettingsChanged: _updateSettings,
      ),
    );
  }
}

class UpadHomePage extends StatelessWidget {
  const UpadHomePage({
    super.key,
    required this.settings,
    required this.server,
    required this.bridge,
    required this.liveState,
    required this.onSettingsChanged,
  });

  final UpadSettings settings;
  final HostServer server;
  final PencilBridge bridge;
  final PencilLiveState liveState;
  final ValueChanged<UpadSettings> onSettingsChanged;

  void _openConnectionDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => ConnectionDialog(server: server, liveState: liveState),
    );
  }

  void _openSettingsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => SettingsDialog(
        initialSettings: settings,
        onChanged: onSettingsChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isPadded =
        Theme.of(context).materialTapTargetSize == MaterialTapTargetSize.padded;
    final headerPadding = isPadded
        ? const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.sm,
          )
        : const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.md,
          );

    return Scaffold(
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: headerPadding,
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AnimatedBuilder(
                        animation: server,
                        builder: (context, _) {
                          final (icon, label) = _statusPresentation(server);
                          return FilledButton.tonalIcon(
                            icon: Icon(icon),
                            label: Text(label),
                            onPressed: () => _openConnectionDialog(context),
                          );
                        },
                      ),
                    ),
                  ),
                  Text('uPad', style: textTheme.titleLarge),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: IconButton.filledTonal(
                        tooltip: 'Settings',
                        icon: const Icon(Icons.settings_outlined),
                        onPressed: () => _openSettingsDialog(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                child: DrawingArea(
                  settings: settings,
                  server: server,
                  bridge: bridge,
                  liveState: liveState,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  (IconData, String) _statusPresentation(HostServer server) {
    return switch (server.phase) {
      ConnectionPhase.starting => (Icons.hourglass_top_outlined, 'Starting'),
      ConnectionPhase.listening => (Icons.usb_outlined, 'Waiting'),
      ConnectionPhase.connected =>
        server.hostStatus?.otdDetected == true
            ? (Icons.check_circle_outline, 'Connected')
            : (Icons.usb_outlined, 'Linked'),
      ConnectionPhase.error => (Icons.error_outline, 'Disconnected'),
    };
  }
}
