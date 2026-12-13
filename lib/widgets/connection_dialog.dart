import 'package:material_ui/material_ui.dart';

import '../services/host_server.dart';
import '../theme/app_tokens.dart';
import 'drawing_area.dart';

class ConnectionDialog extends StatelessWidget {
  const ConnectionDialog({
    super.key,
    required this.server,
    required this.liveState,
  });

  final HostServer server;
  final PencilLiveState liveState;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([server, liveState]),
      builder: (context, _) {
        final hostStatus = server.hostStatus;
        final listenerText = switch (server.phase) {
          ConnectionPhase.starting => 'Starting listener',
          ConnectionPhase.listening =>
            server.allowNetwork
                ? 'Listening on port ${server.listeningPort} (all interfaces)'
                : 'Listening on port ${server.listeningPort} (USB loopback)',
          ConnectionPhase.connected =>
            'Connected on port ${server.listeningPort}',
          ConnectionPhase.error =>
            'Could not start listener: ${server.errorMessage ?? 'unknown error'}',
        };

        final otdText = !server.isConnected
            ? 'Waiting for Linux host'
            : hostStatus == null
            ? 'Checking host status'
            : hostStatus.otdDetected
            ? 'Detected (${hostStatus.tabletName})'
            : hostStatus.uhidActive
            ? 'Virtual tablet active, OTD not detected'
            : 'Virtual tablet inactive';

        final hidrawText = hostStatus?.hidrawPath ?? 'Pending';
        final areaText = hostStatus == null
            ? 'Pending'
            : '${hostStatus.activeAspectRatio.toStringAsFixed(2)}:1 (synced)';
        final rttText = server.lastRttMs != null
            ? '${server.lastRttMs} ms'
            : 'Unavailable';
        final rateText =
            '${server.packetsPerSecond} Hz (${server.packetsSent} sent)';

        final report = server.lastReport;
        final telemetryText = report == null
            ? 'No pencil input yet'
            : 'X ${report.xNorm.toStringAsFixed(2)}, '
                  'Y ${report.yNorm.toStringAsFixed(2)}, '
                  'P ${(report.pressure * 100).round()}%, '
                  'tilt ${report.tiltXDeg.round()}°/${report.tiltYDeg.round()}°, '
                  'roll ${report.rollDeg.round()}°';

        return AlertDialog(
          title: const Text('Connection'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  leading: Icon(_statusIcon(server.phase)),
                  title: const Text('USB listener'),
                  subtitle: Text(listenerText),
                ),
                ListTile(
                  leading: const Icon(Icons.tablet_outlined),
                  title: const Text('OpenTabletDriver'),
                  subtitle: Text(otdText),
                ),
                ListTile(
                  leading: const Icon(Icons.usb_outlined),
                  title: const Text('HID device'),
                  subtitle: Text(hidrawText),
                ),
                ListTile(
                  leading: const Icon(Icons.aspect_ratio_outlined),
                  title: const Text('Active area'),
                  subtitle: Text(areaText),
                ),
                ListTile(
                  leading: const Icon(Icons.speed_outlined),
                  title: const Text('Latency'),
                  subtitle: Text(rttText),
                ),
                ListTile(
                  leading: const Icon(Icons.timeline_outlined),
                  title: const Text('Packet rate'),
                  subtitle: Text(rateText),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Live pencil'),
                  subtitle: Text(telemetryText),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    OutlinedButton(
                      onPressed: server.isConnected ? server.sendPing : null,
                      child: const Text('Ping host'),
                    ),
                    OutlinedButton(
                      onPressed: server.isConnected
                          ? server.sendTestPulse
                          : null,
                      child: const Text('Send test pulse'),
                    ),
                    OutlinedButton(
                      onPressed: server.restart,
                      child: const Text('Restart listener'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            if (server.isConnected)
              TextButton(
                onPressed: server.disconnectClient,
                child: const Text('Disconnect'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  IconData _statusIcon(ConnectionPhase phase) {
    return switch (phase) {
      ConnectionPhase.starting => Icons.hourglass_top_outlined,
      ConnectionPhase.listening => Icons.usb_outlined,
      ConnectionPhase.connected => Icons.check_circle_outline,
      ConnectionPhase.error => Icons.error_outline,
    };
  }
}
