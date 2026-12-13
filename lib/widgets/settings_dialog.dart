import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/upad_settings.dart';
import '../theme/app_tokens.dart';

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({
    super.key,
    required this.initialSettings,
    required this.onChanged,
  });

  final UpadSettings initialSettings;
  final ValueChanged<UpadSettings> onChanged;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late UpadSettings _settings;
  late final TextEditingController _portController;
  String? _portError;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _portController = TextEditingController(text: _settings.port.toString());
  }

  @override
  void dispose() {
    _portController.dispose();
    super.dispose();
  }

  void _update(UpadSettings next) {
    setState(() {
      _settings = next;
    });
    widget.onChanged(next);
  }

  void _onPortChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 1024 || parsed > 65535) {
      setState(() {
        _portError = 'Enter a port from 1024 to 65535';
      });
      return;
    }
    setState(() {
      _portError = null;
    });
    _update(_settings.copyWith(port: parsed));
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset settings?'),
        content: const Text(
          'This restores all connection, Apple Pencil, and canvas settings to their defaults.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      const defaults = UpadSettings();
      _portController.text = defaults.port.toString();
      _portError = null;
      _update(defaults);
    }
  }

  String _gestureLabel(PencilGestureAction action) {
    return switch (action) {
      PencilGestureAction.disabled => 'Disabled',
      PencilGestureAction.toggleEraser => 'Toggle eraser',
      PencilGestureAction.penButton1 => 'Pen button 1',
      PencilGestureAction.penButton2 => 'Pen button 2',
    };
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      title: const Text('Settings'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Appearance', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<AppThemePreference>(
              segments: const [
                ButtonSegment(
                  value: AppThemePreference.system,
                  label: Text('System'),
                ),
                ButtonSegment(
                  value: AppThemePreference.light,
                  label: Text('Light'),
                ),
                ButtonSegment(
                  value: AppThemePreference.dark,
                  label: Text('Dark'),
                ),
              ],
              selected: {_settings.themePreference},
              onSelectionChanged: (selection) {
                _update(_settings.copyWith(themePreference: selection.first));
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              title: const Text('Fullscreen'),
              value: _settings.fullscreen,
              onChanged: (value) {
                _update(_settings.copyWith(fullscreen: value));
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Connection', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _portController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'USB port',
                errorText: _portError,
              ),
              onChanged: _onPortChanged,
            ),
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              title: const Text('Allow network connections'),
              subtitle: const Text('Listen on all interfaces for TCP testing'),
              value: _settings.allowNetwork,
              onChanged: (value) {
                _update(_settings.copyWith(allowNetwork: value));
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Apple Pencil', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<PencilGestureAction>(
              initialValue: _settings.doubleTapAction,
              decoration: const InputDecoration(labelText: 'Double-tap action'),
              items: PencilGestureAction.values
                  .map(
                    (action) => DropdownMenuItem(
                      value: action,
                      child: Text(_gestureLabel(action)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  _update(_settings.copyWith(doubleTapAction: value));
                }
              },
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<PencilGestureAction>(
              initialValue: _settings.squeezeAction,
              decoration: const InputDecoration(labelText: 'Squeeze action'),
              items: PencilGestureAction.values
                  .map(
                    (action) => DropdownMenuItem(
                      value: action,
                      child: Text(_gestureLabel(action)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  _update(_settings.copyWith(squeezeAction: value));
                }
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Pressure curve', style: textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<PressureCurve>(
              segments: const [
                ButtonSegment(
                  value: PressureCurve.linear,
                  label: Text('Linear'),
                ),
                ButtonSegment(value: PressureCurve.soft, label: Text('Soft')),
                ButtonSegment(value: PressureCurve.firm, label: Text('Firm')),
              ],
              selected: {_settings.pressureCurve},
              onSelectionChanged: (selection) {
                _update(_settings.copyWith(pressureCurve: selection.first));
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              title: const Text('Transmit hover'),
              value: _settings.transmitHover,
              onChanged: (value) {
                _update(_settings.copyWith(transmitHover: value));
              },
            ),
            SwitchListTile(
              title: const Text('Transmit tilt'),
              value: _settings.transmitTilt,
              onChanged: (value) {
                _update(_settings.copyWith(transmitTilt: value));
              },
            ),
            SwitchListTile(
              title: const Text('Transmit barrel roll'),
              value: _settings.transmitRoll,
              onChanged: (value) {
                _update(_settings.copyWith(transmitRoll: value));
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Drawing area', style: textTheme.titleSmall),
            SwitchListTile(
              title: const Text('Fill drawing area'),
              subtitle: const Text(
                'Stretch active input across the entire drawing surface',
              ),
              value: _settings.fillDrawingArea,
              onChanged: (value) {
                _update(_settings.copyWith(fillDrawingArea: value));
              },
            ),
            SwitchListTile(
              title: const Text('Show active area outline'),
              subtitle: const Text(
                'Draw a frame around the synced OpenTabletDriver area',
              ),
              value: _settings.showAreaOutline,
              onChanged: (value) {
                _update(_settings.copyWith(showAreaOutline: value));
              },
            ),
            SwitchListTile(
              title: const Text('Show cursor reticle'),
              value: _settings.showCursorReticle,
              onChanged: (value) {
                _update(_settings.copyWith(showCursorReticle: value));
              },
            ),
            SwitchListTile(
              title: const Text('Keep screen awake'),
              value: _settings.keepScreenAwake,
              onChanged: (value) {
                _update(_settings.copyWith(keepScreenAwake: value));
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _confirmReset,
          child: const Text('Reset defaults'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
