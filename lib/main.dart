import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models/upad_settings.dart';
import 'services/host_server.dart';
import 'services/pencil_bridge.dart';
import 'theme/app_tokens.dart';
import 'theme/theme_builder.dart';
import 'widgets/background_layer.dart';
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
    this.persistSettings = true,
  });

  final UpadSettings initialSettings;
  final bool autoStartServer;
  final bool persistSettings;

  @override
  State<UpadApp> createState() => _UpadAppState();
}

class _UpadAppState extends State<UpadApp> {
  late UpadSettings _settings;
  late final PencilBridge _bridge;
  late final HostServer _server;
  late final PencilLiveState _liveState;
  late final AppLifecycleListener _lifecycleListener;
  late ResolvedColorSchemes _resolvedSchemes;
  int _schemeGeneration = 0;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _bridge = PencilBridge();
    _liveState = PencilLiveState();
    _server = HostServer(_settings, 'iPad');
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        unawaited(_applySystemUi(_settings));
      },
      onPause: () {
        if (widget.persistSettings) {
          unawaited(_settings.save());
        }
      },
      onHide: () {
        if (widget.persistSettings) {
          unawaited(_settings.save());
        }
      },
    );
    _resolvedSchemes = buildSeedSchemes(_settings);
    final backgroundBytes = _settings.backgroundImageBytes;
    if (_settings.colorSource == ColorSourceMode.backdrop &&
        backgroundBytes != null) {
      unawaited(_resolveImageSchemes(_settings, backgroundBytes));
    }
    if (widget.autoStartServer) {
      unawaited(_initServices());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_applySystemUi(_settings));
        }
      });
    }
  }

  Future<void> _resolveImageSchemes(
    UpadSettings settings,
    Uint8List imageBytes,
  ) async {
    final generation = ++_schemeGeneration;
    try {
      final schemes = await buildSchemesFromImageBytes(
        imageBytes: imageBytes,
        variant: settings.schemeVariant,
        oledDark: settings.oledDark,
      );
      if (mounted && generation == _schemeGeneration) {
        setState(() {
          _resolvedSchemes = schemes;
        });
      }
    } catch (_) {
      if (mounted && generation == _schemeGeneration) {
        setState(() {
          _resolvedSchemes = buildSeedSchemes(settings);
        });
      }
    }
  }

  Future<void> _initServices() async {
    await _applySystemUi(_settings);
    final info = await _bridge.getDeviceInfo();
    _server.updateDeviceMetadata(deviceName: info.name, aspectRatio: 1.0);
    await _bridge.setKeepScreenAwake(_settings.keepScreenAwake);
    await _server.start();
  }

  Future<void> _applySystemUi(UpadSettings settings) async {
    await SystemChrome.setEnabledSystemUIMode(
      settings.fullscreen
          ? SystemUiMode.immersiveSticky
          : SystemUiMode.edgeToEdge,
    );
    await _bridge.setSystemUiOptions(
      fullscreen: settings.fullscreen,
      deferSystemGestures: settings.deferSystemGestures,
    );
  }

  void _updateSettings(UpadSettings next) {
    final prev = _settings;
    final bgChanged = !identical(
      next.backgroundImageBytes,
      prev.backgroundImageBytes,
    );
    final schemeInputsChanged =
        next.colorSource != prev.colorSource ||
        next.seedColorValue != prev.seedColorValue ||
        next.schemeVariant != prev.schemeVariant ||
        next.oledDark != prev.oledDark ||
        bgChanged;

    setState(() {
      _settings = next;
      if (schemeInputsChanged) {
        final backgroundBytes = next.backgroundImageBytes;
        if (next.colorSource == ColorSourceMode.backdrop &&
            backgroundBytes != null) {
          if (prev.colorSource == ColorSourceMode.backdrop &&
              !bgChanged &&
              next.schemeVariant == prev.schemeVariant &&
              next.oledDark) {
            _resolvedSchemes = ResolvedColorSchemes(
              light: _resolvedSchemes.light,
              dark: applyOledSurface(_resolvedSchemes.dark, true),
            );
          }
          unawaited(_resolveImageSchemes(next, backgroundBytes));
        } else {
          ++_schemeGeneration;
          _resolvedSchemes = buildSeedSchemes(next);
        }
      }
    });
    if (widget.persistSettings) {
      unawaited(next.save());
    }
    unawaited(_server.updateSettings(next));
    unawaited(_bridge.setKeepScreenAwake(next.keepScreenAwake));
    unawaited(_applySystemUi(next));
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _server.dispose();
    _liveState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = _settings.appTitle.trim();
    return MaterialApp(
      title: title.isEmpty ? 'uPad' : title,
      debugShowCheckedModeBanner: false,
      themeMode: _settings.themeMode,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Google Sans',
        colorScheme: _resolvedSchemes.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Google Sans',
        colorScheme: _resolvedSchemes.dark,
      ),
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

class UpadHomePage extends StatefulWidget {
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

  @override
  State<UpadHomePage> createState() => _UpadHomePageState();
}

class _UpadHomePageState extends State<UpadHomePage> {
  final _viewportKey = GlobalKey();

  void _openConnectionDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) =>
          ConnectionDialog(server: widget.server, liveState: widget.liveState),
    );
  }

  void _openSettingsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => SettingsDialog(
        initialSettings: widget.settings,
        onChanged: widget.onSettingsChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final textTheme = Theme.of(context).textTheme;
    final isPadded =
        Theme.of(context).materialTapTargetSize == MaterialTapTargetSize.padded;
    final gap = settings.outerSpacingValue;
    final tapExtra = isPadded ? AppSpacing.xs : 0.0;
    final headerPadding = EdgeInsets.fromLTRB(
      gap,
      (gap - tapExtra).clamp(0.0, double.infinity),
      (gap - tapExtra).clamp(0.0, double.infinity),
      (gap - tapExtra).clamp(0.0, double.infinity),
    );

    final backgroundBytes = settings.backgroundImageBytes;
    final hasSurroundingBackground =
        backgroundBytes != null && settings.showsBackgroundInSurrounding;

    return LayoutBuilder(
      key: _viewportKey,
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        final scaffold = Scaffold(
          backgroundColor: hasSurroundingBackground ? Colors.transparent : null,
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
                            animation: widget.server,
                            builder: (context, _) {
                              final (icon, label) = _statusPresentation(
                                widget.server,
                              );
                              return FilledButton.tonalIcon(
                                icon: Icon(icon),
                                label: Text(label),
                                onPressed: () => _openConnectionDialog(context),
                              );
                            },
                          ),
                        ),
                      ),
                      if (settings.showAppTitle &&
                          settings.appTitle.trim().isNotEmpty)
                        Text(settings.appTitle, style: textTheme.titleLarge),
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
                  bottom: !settings.ignoreBottomSafeArea,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(gap, 0, gap, gap),
                    child: DrawingArea(
                      settings: settings,
                      server: widget.server,
                      bridge: widget.bridge,
                      liveState: widget.liveState,
                      viewportKey: _viewportKey,
                      viewportSize: viewportSize,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        if (!hasSurroundingBackground) {
          return scaffold;
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Theme.of(context).colorScheme.surface),
            BackgroundLayer(
              imageBytes: backgroundBytes,
              fit: settings.boxFit,
              blur: settings.surroundingBlur,
              dim: settings.surroundingDim,
              opacity: settings.surroundingOpacity,
            ),
            scaffold,
          ],
        );
      },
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
