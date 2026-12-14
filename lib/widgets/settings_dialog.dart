import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/upad_settings.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_builder.dart';
import 'color_picker_dialog.dart';
import 'reticle_painter.dart';
import 'settings_previews.dart';

enum _SettingsTab { theme, backdrop, canvas, input }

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
  _SettingsTab _tab = _SettingsTab.theme;
  late UpadSettings _settings;
  late final TextEditingController _portController;
  late final TextEditingController _titleController;
  String? _portError;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _portController = TextEditingController(text: _settings.port.toString());
    _titleController = TextEditingController(text: _settings.appTitle);
  }

  @override
  void dispose() {
    _portController.dispose();
    _titleController.dispose();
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
          'This restores all appearance, backdrop, canvas, Apple Pencil, and connection settings to their defaults.',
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
      _titleController.text = defaults.appTitle;
      _portError = null;
      _update(defaults);
    }
  }

  Future<Uint8List?> _pickImageBytes() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
      );
      if (picked == null) {
        return null;
      }
      final bytes = await picked.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } on PlatformException {
      return null;
    }
  }

  Future<void> _pickBackgroundImage() async {
    final bytes = await _pickImageBytes();
    if (!mounted || bytes == null) {
      return;
    }
    final nextPlacement =
        _settings.backgroundPlacement == BackgroundPlacement.none
        ? BackgroundPlacement.drawingArea
        : _settings.backgroundPlacement;
    _update(
      _settings.copyWith(
        backgroundImageBytes: bytes,
        backgroundPlacement: nextPlacement,
      ),
    );
  }

  Future<void> _pickColor({
    required String title,
    required Color initialColor,
    required ValueChanged<Color> onPicked,
  }) async {
    final selected = await showDialog<Color>(
      context: context,
      builder: (_) =>
          ColorPickerDialog(title: title, initialColor: initialColor),
    );
    if (!mounted || selected == null) {
      return;
    }
    onPicked(selected);
  }

  String _formatHex(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  String _gestureLabel(PencilGestureAction action) {
    return switch (action) {
      PencilGestureAction.disabled => 'Disabled',
      PencilGestureAction.toggleEraser => 'Toggle eraser',
      PencilGestureAction.penButton1 => 'Pen button 1',
      PencilGestureAction.penButton2 => 'Pen button 2',
    };
  }

  String _backgroundFitLabel(BackgroundFit fit) {
    return switch (fit) {
      BackgroundFit.cover => 'Cover',
      BackgroundFit.contain => 'Contain',
      BackgroundFit.fill => 'Fill',
      BackgroundFit.fitWidth => 'Fit width',
      BackgroundFit.fitHeight => 'Fit height',
      BackgroundFit.none => 'Original size',
    };
  }

  String _outlineColorModeLabel(OutlineColorMode mode) {
    return switch (mode) {
      OutlineColorMode.subtle => 'Subtle',
      OutlineColorMode.outline => 'Border',
      OutlineColorMode.accent => 'Accent',
      OutlineColorMode.tertiary => 'Tertiary',
      OutlineColorMode.contrast => 'Contrast',
      OutlineColorMode.custom => 'Custom',
    };
  }

  String _reticleStyleLabel(ReticleStyle style) {
    return switch (style) {
      ReticleStyle.standard => 'Standard',
      ReticleStyle.dot => 'Dot',
      ReticleStyle.glowingDot => 'Glowing dot',
      ReticleStyle.laserPointer => 'Laser pointer',
      ReticleStyle.crosshair => 'Crosshair',
      ReticleStyle.crossRing => 'Cross and ring',
      ReticleStyle.ring => 'Ring',
    };
  }

  String _reticleColorModeLabel(ReticleColorMode mode) {
    return switch (mode) {
      ReticleColorMode.accent => 'Accent',
      ReticleColorMode.contrast => 'Contrast',
      ReticleColorMode.tertiary => 'Tertiary',
      ReticleColorMode.custom => 'Custom',
    };
  }

  Widget _buildColorTile({
    required String title,
    required Color color,
    required VoidCallback onChoose,
    IconData icon = Icons.circle,
  }) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title),
      subtitle: Text(_formatHex(color)),
      trailing: FilledButton.tonal(
        onPressed: onChoose,
        child: const Text('Choose'),
      ),
    );
  }

  List<Widget> _buildThemeTab(TextTheme textTheme, ColorScheme colorScheme) {
    final previewSeed = _settings.colorSource == ColorSourceMode.backdrop
        ? colorScheme.primary
        : _settings.seedColor;

    return [
      Text('Brightness', style: textTheme.bodyMedium),
      const SizedBox(height: AppSpacing.sm),
      SegmentedButton<AppThemePreference>(
        segments: const [
          ButtonSegment(
            value: AppThemePreference.system,
            label: Text('System'),
          ),
          ButtonSegment(value: AppThemePreference.light, label: Text('Light')),
          ButtonSegment(value: AppThemePreference.dark, label: Text('Dark')),
        ],
        selected: {_settings.themePreference},
        onSelectionChanged: (selection) {
          _update(_settings.copyWith(themePreference: selection.first));
        },
      ),
      const SizedBox(height: AppSpacing.sm),
      SwitchListTile(
        title: const Text('OLED dark'),
        subtitle: const Text('Use pure black surfaces in dark theme'),
        value: _settings.oledDark,
        onChanged: (value) {
          _update(_settings.copyWith(oledDark: value));
        },
      ),
      const SizedBox(height: AppSpacing.sm),
      DropdownButtonFormField<DynamicSchemeVariant>(
        key: ValueKey(_settings.schemeVariant),
        initialValue: _settings.schemeVariant,
        decoration: const InputDecoration(labelText: 'Color engine'),
        items: DynamicSchemeVariant.values
            .map(
              (variant) => DropdownMenuItem(
                value: variant,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(
                      painter: SchemeTriadPainter(
                        scheme: ColorScheme.fromSeed(
                          seedColor: previewSeed,
                          brightness: colorScheme.brightness,
                          dynamicSchemeVariant: variant,
                        ),
                        borderColor: colorScheme.outlineVariant,
                      ),
                      child: const SizedBox(
                        width: AppSpacing.xl,
                        height: AppSpacing.lg,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text(schemeVariantLabel(variant)),
                  ],
                ),
              ),
            )
            .toList(),
        onChanged: (value) {
          if (value != null) {
            _update(_settings.copyWith(schemeVariant: value));
          }
        },
      ),
      const SizedBox(height: AppSpacing.md),
      Text('Color source', style: textTheme.bodyMedium),
      const SizedBox(height: AppSpacing.sm),
      SegmentedButton<ColorSourceMode>(
        segments: const [
          ButtonSegment(value: ColorSourceMode.preset, label: Text('Preset')),
          ButtonSegment(value: ColorSourceMode.custom, label: Text('Custom')),
          ButtonSegment(
            value: ColorSourceMode.backdrop,
            label: Text('Backdrop'),
          ),
        ],
        selected: {_settings.colorSource},
        onSelectionChanged: (selection) {
          _update(_settings.copyWith(colorSource: selection.first));
        },
      ),
      const SizedBox(height: AppSpacing.sm),
      if (_settings.colorSource == ColorSourceMode.preset)
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: kMaterialColorPresets
              .map(
                (preset) => ChoiceChip(
                  avatar: Icon(Icons.circle, color: preset.color),
                  label: Text(preset.label),
                  selected: _settings.seedColorValue == preset.color.toARGB32(),
                  onSelected: (_) {
                    _update(
                      _settings.copyWith(
                        colorSource: ColorSourceMode.preset,
                        seedColorValue: preset.color.toARGB32(),
                      ),
                    );
                  },
                ),
              )
              .toList(),
        ),
      if (_settings.colorSource == ColorSourceMode.custom)
        _buildColorTile(
          icon: Icons.palette_outlined,
          title: 'Custom color',
          color: _settings.seedColor,
          onChoose: () => _pickColor(
            title: 'Choose custom color',
            initialColor: _settings.seedColor,
            onPicked: (color) => _update(
              _settings.copyWith(
                colorSource: ColorSourceMode.custom,
                seedColorValue: color.toARGB32(),
              ),
            ),
          ),
        ),
      if (_settings.colorSource == ColorSourceMode.backdrop)
        ListTile(
          leading: const Icon(Icons.wallpaper_outlined),
          title: const Text('Backdrop colors'),
          subtitle: Text(
            _settings.hasBackgroundImage
                ? 'Matched from the current backdrop image'
                : 'Pick a backdrop image to extract colors',
          ),
          trailing: FilledButton.tonal(
            onPressed: () {
              setState(() {
                _tab = _SettingsTab.backdrop;
              });
            },
            child: Text(_settings.hasBackgroundImage ? 'Change' : 'Pick'),
          ),
        ),
    ];
  }

  List<Widget> _buildZoneEffectsControls({
    required TextTheme textTheme,
    required String? heading,
    required double blur,
    required ValueChanged<double> onBlurChanged,
    required double dim,
    required ValueChanged<double> onDimChanged,
    required double opacity,
    required ValueChanged<double> onOpacityChanged,
  }) {
    return [
      if (heading != null) ...[
        const SizedBox(height: AppSpacing.md),
        Text(heading, style: textTheme.titleSmall),
      ],
      const SizedBox(height: AppSpacing.sm),
      Text('Blur (${blur.round()})', style: textTheme.bodyMedium),
      Slider(
        min: 0,
        max: 32,
        divisions: 32,
        value: blur,
        onChanged: onBlurChanged,
      ),
      Text('Dim (${(dim * 100).round()}%)', style: textTheme.bodyMedium),
      Slider(
        min: 0,
        max: 0.85,
        divisions: 17,
        value: dim,
        onChanged: onDimChanged,
      ),
      Text(
        'Opacity (${(opacity * 100).round()}%)',
        style: textTheme.bodyMedium,
      ),
      Slider(
        min: 0.15,
        max: 1.0,
        divisions: 17,
        value: opacity,
        onChanged: onOpacityChanged,
      ),
    ];
  }

  List<Widget> _buildBackdropTab(TextTheme textTheme) {
    final bothZones =
        _settings.showsBackgroundInDrawingArea &&
        _settings.showsBackgroundInSurrounding;

    return [
      BackgroundPreviewCard(settings: _settings),
      const SizedBox(height: AppSpacing.md),
      Text('Layout', style: textTheme.titleSmall),
      SwitchListTile(
        title: const Text('Fullscreen'),
        value: _settings.fullscreen,
        onChanged: (value) {
          _update(_settings.copyWith(fullscreen: value));
        },
      ),
      SwitchListTile(
        title: const Text('Ignore bottom safe area'),
        subtitle: const Text('Extend drawing surface under the gesture bar'),
        value: _settings.ignoreBottomSafeArea,
        onChanged: (value) {
          _update(_settings.copyWith(ignoreBottomSafeArea: value));
        },
      ),
      SwitchListTile(
        title: const Text('Require double swipe to exit'),
        subtitle: const Text('Defer system edge gestures'),
        value: _settings.deferSystemGestures,
        onChanged: (value) {
          _update(_settings.copyWith(deferSystemGestures: value));
        },
      ),
      SwitchListTile(
        title: const Text('Show title'),
        subtitle: const Text('Display a label in the header'),
        value: _settings.showAppTitle,
        onChanged: (value) {
          _update(_settings.copyWith(showAppTitle: value));
        },
      ),
      if (_settings.showAppTitle) ...[
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _titleController,
          decoration: const InputDecoration(labelText: 'Header label'),
          onChanged: (value) {
            _update(_settings.copyWith(appTitle: value));
          },
        ),
      ],
      const SizedBox(height: AppSpacing.sm),
      Text('Outer spacing', style: textTheme.bodyMedium),
      const SizedBox(height: AppSpacing.sm),
      SegmentedButton<OuterSpacing>(
        segments: const [
          ButtonSegment(value: OuterSpacing.compact, label: Text('Compact')),
          ButtonSegment(value: OuterSpacing.standard, label: Text('Standard')),
          ButtonSegment(value: OuterSpacing.spacious, label: Text('Spacious')),
        ],
        selected: {_settings.outerSpacing},
        onSelectionChanged: (selection) {
          _update(_settings.copyWith(outerSpacing: selection.first));
        },
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        'Corner radius (${_settings.cornerRadius.round()})',
        style: textTheme.bodyMedium,
      ),
      Slider(
        min: 0,
        max: 32,
        divisions: 16,
        value: _settings.cornerRadius,
        onChanged: (value) {
          _update(_settings.copyWith(cornerRadius: value));
        },
      ),
      const SizedBox(height: AppSpacing.md),
      Text('Background image', style: textTheme.titleSmall),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          FilledButton.tonalIcon(
            icon: const Icon(Icons.image_outlined),
            label: Text(
              _settings.hasBackgroundImage ? 'Change image' : 'Pick image',
            ),
            onPressed: _pickBackgroundImage,
          ),
          if (_settings.hasBackgroundImage)
            OutlinedButton.icon(
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove'),
              onPressed: () {
                _update(
                  _settings.copyWith(
                    clearBackgroundImage: true,
                    colorSource:
                        _settings.colorSource == ColorSourceMode.backdrop
                        ? ColorSourceMode.preset
                        : _settings.colorSource,
                  ),
                );
              },
            ),
        ],
      ),
      if (_settings.hasBackgroundImage) ...[
        const SizedBox(height: AppSpacing.md),
        Text('Image placement', style: textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.sm),
        SegmentedButton<BackgroundPlacement>(
          segments: const [
            ButtonSegment(value: BackgroundPlacement.none, label: Text('Off')),
            ButtonSegment(
              value: BackgroundPlacement.drawingArea,
              label: Text('Drawing'),
            ),
            ButtonSegment(
              value: BackgroundPlacement.surrounding,
              label: Text('Around'),
            ),
            ButtonSegment(value: BackgroundPlacement.both, label: Text('Both')),
          ],
          selected: {_settings.backgroundPlacement},
          onSelectionChanged: (selection) {
            _update(_settings.copyWith(backgroundPlacement: selection.first));
          },
        ),
        if (_settings.backgroundPlacement != BackgroundPlacement.none) ...[
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<BackgroundFit>(
            key: ValueKey(_settings.backgroundFit),
            initialValue: _settings.backgroundFit,
            decoration: const InputDecoration(labelText: 'Image fit'),
            items: BackgroundFit.values
                .map(
                  (fit) => DropdownMenuItem(
                    value: fit,
                    child: Text(_backgroundFitLabel(fit)),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                _update(_settings.copyWith(backgroundFit: value));
              }
            },
          ),
        ],
        if (_settings.showsBackgroundInDrawingArea)
          ..._buildZoneEffectsControls(
            textTheme: textTheme,
            heading: bothZones ? 'Drawing area image' : null,
            blur: _settings.drawingBlur,
            onBlurChanged: (value) =>
                _update(_settings.copyWith(drawingBlur: value)),
            dim: _settings.drawingDim,
            onDimChanged: (value) =>
                _update(_settings.copyWith(drawingDim: value)),
            opacity: _settings.drawingOpacity,
            onOpacityChanged: (value) =>
                _update(_settings.copyWith(drawingOpacity: value)),
          ),
        if (_settings.showsBackgroundInSurrounding)
          ..._buildZoneEffectsControls(
            textTheme: textTheme,
            heading: bothZones ? 'Surrounding area image' : null,
            blur: _settings.surroundingBlur,
            onBlurChanged: (value) =>
                _update(_settings.copyWith(surroundingBlur: value)),
            dim: _settings.surroundingDim,
            onDimChanged: (value) =>
                _update(_settings.copyWith(surroundingDim: value)),
            opacity: _settings.surroundingOpacity,
            onOpacityChanged: (value) =>
                _update(_settings.copyWith(surroundingOpacity: value)),
          ),
      ],
    ];
  }

  List<Widget> _buildCanvasTab(TextTheme textTheme, ColorScheme colorScheme) {
    return [
      ReticlePreviewCard(settings: _settings),
      const SizedBox(height: AppSpacing.md),
      Text('Surface', style: textTheme.titleSmall),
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
      const SizedBox(height: AppSpacing.sm),
      Text('Surface fill', style: textTheme.bodyMedium),
      const SizedBox(height: AppSpacing.sm),
      SegmentedButton<CanvasSurfaceMode>(
        segments: const [
          ButtonSegment(value: CanvasSurfaceMode.theme, label: Text('Theme')),
          ButtonSegment(value: CanvasSurfaceMode.tinted, label: Text('Tinted')),
          ButtonSegment(value: CanvasSurfaceMode.custom, label: Text('Custom')),
        ],
        selected: {_settings.canvasSurfaceMode},
        onSelectionChanged: (selection) {
          _update(_settings.copyWith(canvasSurfaceMode: selection.first));
        },
      ),
      if (_settings.canvasSurfaceMode == CanvasSurfaceMode.custom) ...[
        const SizedBox(height: AppSpacing.sm),
        _buildColorTile(
          title: 'Surface color',
          color: _settings.canvasCustomColor,
          onChoose: () => _pickColor(
            title: 'Choose surface color',
            initialColor: _settings.canvasCustomColor,
            onPicked: (color) => _update(
              _settings.copyWith(
                canvasSurfaceMode: CanvasSurfaceMode.custom,
                canvasCustomColorValue: color.toARGB32(),
              ),
            ),
          ),
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      Text('Surface grid', style: textTheme.bodyMedium),
      const SizedBox(height: AppSpacing.sm),
      SegmentedButton<CanvasGridStyle>(
        segments: const [
          ButtonSegment(value: CanvasGridStyle.none, label: Text('Off')),
          ButtonSegment(value: CanvasGridStyle.dots, label: Text('Dots')),
          ButtonSegment(value: CanvasGridStyle.lines, label: Text('Lines')),
        ],
        selected: {_settings.canvasGridStyle},
        onSelectionChanged: (selection) {
          _update(_settings.copyWith(canvasGridStyle: selection.first));
        },
      ),
      const SizedBox(height: AppSpacing.lg),
      Text('Active area outline', style: textTheme.titleSmall),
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
      if (_settings.showAreaOutline) ...[
        const SizedBox(height: AppSpacing.sm),
        DropdownButtonFormField<OutlineColorMode>(
          key: ValueKey(_settings.outlineColorMode),
          initialValue: _settings.outlineColorMode,
          decoration: const InputDecoration(labelText: 'Outline color'),
          items: OutlineColorMode.values
              .map(
                (mode) => DropdownMenuItem(
                  value: mode,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        color: resolveOutlineColor(
                          colorScheme,
                          _settings.copyWith(outlineColorMode: mode),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(_outlineColorModeLabel(mode)),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) {
              _update(_settings.copyWith(outlineColorMode: value));
            }
          },
        ),
        if (_settings.outlineColorMode == OutlineColorMode.custom) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildColorTile(
            title: 'Custom outline color',
            color: _settings.outlineCustomColor,
            onChoose: () => _pickColor(
              title: 'Choose outline color',
              initialColor: _settings.outlineCustomColor,
              onPicked: (color) => _update(
                _settings.copyWith(
                  outlineColorMode: OutlineColorMode.custom,
                  outlineCustomColorValue: color.toARGB32(),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'Outline width (${_settings.outlineWidth.toStringAsFixed(1)})',
          style: textTheme.bodyMedium,
        ),
        Slider(
          min: 1.0,
          max: 4.0,
          divisions: 6,
          value: _settings.outlineWidth,
          onChanged: (value) {
            _update(_settings.copyWith(outlineWidth: value));
          },
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      Text('Cursor reticle', style: textTheme.titleSmall),
      SwitchListTile(
        title: const Text('Show cursor reticle'),
        value: _settings.showCursorReticle,
        onChanged: (value) {
          _update(_settings.copyWith(showCursorReticle: value));
        },
      ),
      if (_settings.showCursorReticle) ...[
        const SizedBox(height: AppSpacing.sm),
        DropdownButtonFormField<ReticleStyle>(
          key: ValueKey(_settings.reticleStyle),
          initialValue: _settings.reticleStyle,
          decoration: const InputDecoration(labelText: 'Reticle style'),
          items: ReticleStyle.values
              .map(
                (style) => DropdownMenuItem(
                  value: style,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomPaint(
                        painter: ReticleGlyphPainter(
                          style: style,
                          colorScheme: colorScheme,
                          colorMode: _settings.reticleColorMode,
                          customColor: _settings.reticleCustomColor,
                        ),
                        child: const SizedBox.square(dimension: AppSpacing.lg),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(_reticleStyleLabel(style)),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) {
              _update(_settings.copyWith(reticleStyle: value));
            }
          },
        ),
        const SizedBox(height: AppSpacing.md),
        Text('Reticle size', style: textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.sm),
        SegmentedButton<ReticleSize>(
          segments: const [
            ButtonSegment(value: ReticleSize.small, label: Text('Small')),
            ButtonSegment(value: ReticleSize.medium, label: Text('Medium')),
            ButtonSegment(value: ReticleSize.large, label: Text('Large')),
          ],
          selected: {_settings.reticleSize},
          onSelectionChanged: (selection) {
            _update(_settings.copyWith(reticleSize: selection.first));
          },
        ),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<ReticleColorMode>(
          key: ValueKey(_settings.reticleColorMode),
          initialValue: _settings.reticleColorMode,
          decoration: const InputDecoration(labelText: 'Reticle color'),
          items: ReticleColorMode.values
              .map(
                (mode) => DropdownMenuItem(
                  value: mode,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        color: resolveReticleAccent(
                          colorScheme: colorScheme,
                          colorMode: mode,
                          customColor: _settings.reticleCustomColor,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(_reticleColorModeLabel(mode)),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) {
              _update(_settings.copyWith(reticleColorMode: value));
            }
          },
        ),
        if (_settings.reticleColorMode == ReticleColorMode.custom) ...[
          const SizedBox(height: AppSpacing.sm),
          _buildColorTile(
            title: 'Custom reticle color',
            color: _settings.reticleCustomColor,
            onChoose: () => _pickColor(
              title: 'Choose reticle color',
              initialColor: _settings.reticleCustomColor,
              onPicked: (color) => _update(
                _settings.copyWith(
                  reticleColorMode: ReticleColorMode.custom,
                  reticleCustomColorValue: color.toARGB32(),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'Reticle opacity (${(_settings.reticleOpacity * 100).round()}%)',
          style: textTheme.bodyMedium,
        ),
        Slider(
          min: 0.25,
          max: 1.0,
          divisions: 15,
          value: _settings.reticleOpacity,
          onChanged: (value) {
            _update(_settings.copyWith(reticleOpacity: value));
          },
        ),
      ],
    ];
  }

  List<Widget> _buildInputTab(TextTheme textTheme) {
    return [
      Text('Apple Pencil', style: textTheme.titleSmall),
      const SizedBox(height: AppSpacing.sm),
      DropdownButtonFormField<PencilGestureAction>(
        key: ValueKey(_settings.doubleTapAction),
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
        key: ValueKey(_settings.squeezeAction),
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
          ButtonSegment(value: PressureCurve.linear, label: Text('Linear')),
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
      Text('Device and connection', style: textTheme.titleSmall),
      SwitchListTile(
        title: const Text('Keep screen awake'),
        value: _settings.keepScreenAwake,
        onChanged: (value) {
          _update(_settings.copyWith(keepScreenAwake: value));
        },
      ),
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
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;

    final bodyChildren = switch (_tab) {
      _SettingsTab.theme => _buildThemeTab(textTheme, colorScheme),
      _SettingsTab.backdrop => _buildBackdropTab(textTheme),
      _SettingsTab.canvas => _buildCanvasTab(textTheme, colorScheme),
      _SettingsTab.input => _buildInputTab(textTheme),
    };

    return AlertDialog(
      title: const Text('Settings'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<_SettingsTab>(
            segments: const [
              ButtonSegment(value: _SettingsTab.theme, label: Text('Theme')),
              ButtonSegment(
                value: _SettingsTab.backdrop,
                label: Text('Backdrop'),
              ),
              ButtonSegment(value: _SettingsTab.canvas, label: Text('Canvas')),
              ButtonSegment(value: _SettingsTab.input, label: Text('Input')),
            ],
            selected: {_tab},
            onSelectionChanged: (selection) {
              setState(() {
                _tab = selection.first;
              });
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: bodyChildren,
              ),
            ),
          ),
        ],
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
