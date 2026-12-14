import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

class ColorPickerDialog extends StatefulWidget {
  const ColorPickerDialog({
    super.key,
    required this.title,
    required this.initialColor,
  });

  final String title;
  final Color initialColor;

  @override
  State<ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<ColorPickerDialog> {
  late int _red;
  late int _green;
  late int _blue;
  late final TextEditingController _hexController;
  String? _hexError;

  @override
  void initState() {
    super.initState();
    _red = (widget.initialColor.r * 255.0).round().clamp(0, 255);
    _green = (widget.initialColor.g * 255.0).round().clamp(0, 255);
    _blue = (widget.initialColor.b * 255.0).round().clamp(0, 255);
    _hexController = TextEditingController(text: _formatHex(_currentColor));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  Color get _currentColor => Color.fromARGB(255, _red, _green, _blue);

  String _formatHex(Color c) {
    final rgb = c.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  void _syncHexFromChannels() {
    _hexController.text = _formatHex(_currentColor);
    _hexError = null;
  }

  void _onHexChanged(String raw) {
    final cleaned = raw.trim().replaceFirst('#', '');
    if (cleaned.length != 6) {
      setState(() {
        _hexError = 'Enter 6 hex characters';
      });
      return;
    }
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed == null) {
      setState(() {
        _hexError = 'Invalid hex color';
      });
      return;
    }
    setState(() {
      _red = (parsed >> 16) & 0xFF;
      _green = (parsed >> 8) & 0xFF;
      _blue = parsed & 0xFF;
      _hexError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              clipBehavior: Clip.antiAlias,
              child: CustomPaint(
                painter: _ColorPreviewPainter(_currentColor),
                child: const Padding(
                  padding: EdgeInsets.all(AppSpacing.xxl),
                  child: Row(children: [Spacer()]),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _hexController,
              decoration: InputDecoration(
                labelText: 'Hex color',
                errorText: _hexError,
              ),
              onChanged: _onHexChanged,
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Red: $_red', style: textTheme.bodyMedium),
            Slider(
              value: _red.toDouble(),
              min: 0,
              max: 255,
              onChanged: (value) {
                setState(() {
                  _red = value.round();
                  _syncHexFromChannels();
                });
              },
            ),
            Text('Green: $_green', style: textTheme.bodyMedium),
            Slider(
              value: _green.toDouble(),
              min: 0,
              max: 255,
              onChanged: (value) {
                setState(() {
                  _green = value.round();
                  _syncHexFromChannels();
                });
              },
            ),
            Text('Blue: $_blue', style: textTheme.bodyMedium),
            Slider(
              value: _blue.toDouble(),
              min: 0,
              max: 255,
              onChanged: (value) {
                setState(() {
                  _blue = value.round();
                  _syncHexFromChannels();
                });
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _hexError == null
              ? () => Navigator.of(context).pop(_currentColor)
              : null,
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _ColorPreviewPainter extends CustomPainter {
  _ColorPreviewPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ColorPreviewPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
