import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/upad_settings.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_builder.dart';
import 'background_layer.dart';
import 'canvas_surface_painter.dart';
import 'reticle_painter.dart';

class SchemeTriadPainter extends CustomPainter {
  const SchemeTriadPainter({required this.scheme, required this.borderColor});

  final ColorScheme scheme;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [scheme.primary, scheme.secondary, scheme.tertiary];
    final radius = size.height * 0.28;
    final step = size.width / 4;
    final cy = size.height / 2;
    final strokePaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (var i = 0; i < colors.length; i++) {
      final center = Offset(step * (i + 1), cy);
      canvas.drawCircle(center, radius, Paint()..color = colors[i]);
      canvas.drawCircle(center, radius, strokePaint);
    }
  }

  @override
  bool shouldRepaint(SchemeTriadPainter oldDelegate) {
    return oldDelegate.scheme.primary != scheme.primary ||
        oldDelegate.scheme.secondary != scheme.secondary ||
        oldDelegate.scheme.tertiary != scheme.tertiary ||
        oldDelegate.borderColor != borderColor;
  }
}

class BackgroundPreviewCard extends StatelessWidget {
  const BackgroundPreviewCard({
    super.key,
    required this.imageBytes,
    required this.settings,
  });

  final Uint8List? imageBytes;
  final UpadSettings settings;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bytes = imageBytes;
    final hasSurrounding =
        bytes != null && settings.showsBackgroundInSurrounding;
    final hasDrawing = bytes != null && settings.showsBackgroundInDrawingArea;
    final previewGap = settings.outerSpacingValue * 0.5;
    final previewRadius = settings.cornerRadius * 0.5;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 2,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: colorScheme.surface),
            if (hasSurrounding)
              BackgroundLayer(
                imageBytes: bytes,
                fit: settings.boxFit,
                blur: settings.surroundingBlur * 0.5,
                dim: settings.surroundingDim,
                opacity: settings.surroundingOpacity,
              ),
            Padding(
              padding: EdgeInsets.all(previewGap),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: AppSpacing.lg,
                    child: CustomPaint(
                      painter: _MiniHeaderPainter(
                        colorScheme: colorScheme,
                        showTitle: settings.showAppTitle,
                      ),
                    ),
                  ),
                  SizedBox(height: previewGap),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(previewRadius),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (hasDrawing) ...[
                            ColoredBox(
                              color: resolveCanvasFillColor(
                                colorScheme,
                                settings,
                              ),
                            ),
                            BackgroundLayer(
                              imageBytes: bytes,
                              fit: settings.boxFit,
                              blur: settings.drawingBlur * 0.5,
                              dim: settings.drawingDim,
                              opacity: settings.drawingOpacity,
                            ),
                          ],
                          CustomPaint(
                            painter: _MiniCanvasPainter(
                              colorScheme: colorScheme,
                              settings: settings.copyWith(
                                cornerRadius: previewRadius,
                                outlineWidth: (settings.outlineWidth * 0.6)
                                    .clamp(0.8, 3.0),
                              ),
                              hasBackground: hasDrawing,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniHeaderPainter extends CustomPainter {
  const _MiniHeaderPainter({
    required this.colorScheme,
    required this.showTitle,
  });

  final ColorScheme colorScheme;
  final bool showTitle;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final pillPaint = Paint()..color = colorScheme.secondaryContainer;
    final pillHeight = size.height * 0.85;
    final pillRadius = Radius.circular(pillHeight / 2);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * 0.1, cy),
          width: size.width * 0.2,
          height: pillHeight,
        ),
        pillRadius,
      ),
      pillPaint,
    );

    if (showTitle) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width / 2, cy),
            width: size.width * 0.14,
            height: size.height * 0.35,
          ),
          Radius.circular(size.height * 0.175),
        ),
        Paint()..color = colorScheme.onSurface.withValues(alpha: 0.75),
      );
    }

    canvas.drawCircle(
      Offset(size.width - pillHeight / 2, cy),
      pillHeight / 2,
      pillPaint,
    );
  }

  @override
  bool shouldRepaint(_MiniHeaderPainter oldDelegate) {
    return oldDelegate.colorScheme != colorScheme ||
        oldDelegate.showTitle != showTitle;
  }
}

class _MiniCanvasPainter extends CustomPainter {
  const _MiniCanvasPainter({
    required this.colorScheme,
    required this.settings,
    required this.hasBackground,
  });

  final ColorScheme colorScheme;
  final UpadSettings settings;
  final bool hasBackground;

  @override
  void paint(Canvas canvas, Size size) {
    paintCanvasSurface(
      canvas: canvas,
      size: size,
      activeRect: Offset.zero & size,
      colorScheme: colorScheme,
      settings: settings,
      hasBackground: hasBackground,
    );
  }

  @override
  bool shouldRepaint(_MiniCanvasPainter oldDelegate) {
    return oldDelegate.colorScheme != colorScheme ||
        oldDelegate.settings != settings ||
        oldDelegate.hasBackground != hasBackground;
  }
}

class ReticlePreviewCard extends StatefulWidget {
  const ReticlePreviewCard({
    super.key,
    required this.settings,
    this.backgroundBytes,
  });

  final UpadSettings settings;
  final Uint8List? backgroundBytes;

  @override
  State<ReticlePreviewCard> createState() => _ReticlePreviewCardState();
}

class _ReticlePreviewCardState extends State<ReticlePreviewCard> {
  Offset? _pointerPosition;
  bool _isPressed = false;
  double _pressure = 0.7;

  void _updatePointer(PointerEvent event, bool pressed) {
    setState(() {
      _pointerPosition = event.localPosition;
      _isPressed = pressed;
      if (event.pressureMax > 0 && event.pressure > 0) {
        _pressure = (event.pressure / event.pressureMax).clamp(0.1, 1.0);
      } else {
        _pressure = pressed ? 0.7 : 0.0;
      }
    });
  }

  void _clearPointer() {
    setState(() {
      _pointerPosition = null;
      _isPressed = false;
      _pressure = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final hasBackground =
        widget.backgroundBytes != null &&
        widget.settings.showsBackgroundInDrawingArea;

    return Material(
      type: MaterialType.card,
      color: resolveCanvasFillColor(colorScheme, widget.settings),
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(widget.settings.cornerRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 2,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _updatePointer(e, true),
          onPointerMove: (e) => _updatePointer(e, true),
          onPointerUp: (_) => _clearPointer(),
          onPointerCancel: (_) => _clearPointer(),
          onPointerHover: (e) => _updatePointer(e, false),
          child: MouseRegion(
            onExit: (_) => _clearPointer(),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasBackground)
                  BackgroundLayer(
                    imageBytes: widget.backgroundBytes!,
                    fit: widget.settings.boxFit,
                    blur: widget.settings.drawingBlur,
                    dim: widget.settings.drawingDim,
                    opacity: widget.settings.drawingOpacity,
                  ),
                CustomPaint(
                  painter: _ReticlePreviewPainter(
                    colorScheme: colorScheme,
                    settings: widget.settings,
                    hasBackground: hasBackground,
                    pointerPosition: _pointerPosition,
                    isPressed: _isPressed,
                    pressure: _pressure,
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: _pointerPosition == null
                        ? Row(
                            children: [
                              Expanded(
                                child: Center(
                                  child: Text(
                                    'Hover',
                                    style: textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Center(
                                  child: Text(
                                    'Press',
                                    style: textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Text(
                            _isPressed ? 'Pressing' : 'Hovering',
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReticlePreviewPainter extends CustomPainter {
  const _ReticlePreviewPainter({
    required this.colorScheme,
    required this.settings,
    required this.hasBackground,
    required this.pointerPosition,
    required this.isPressed,
    required this.pressure,
  });

  final ColorScheme colorScheme;
  final UpadSettings settings;
  final bool hasBackground;
  final Offset? pointerPosition;
  final bool isPressed;
  final double pressure;

  @override
  void paint(Canvas canvas, Size size) {
    paintCanvasSurface(
      canvas: canvas,
      size: size,
      activeRect: Offset.zero & size,
      colorScheme: colorScheme,
      settings: settings,
      hasBackground: hasBackground,
    );

    if (!settings.showCursorReticle) {
      return;
    }

    if (pointerPosition != null) {
      paintReticle(
        canvas: canvas,
        center: pointerPosition!,
        colorScheme: colorScheme,
        style: settings.reticleStyle,
        size: settings.reticleSize,
        colorMode: settings.reticleColorMode,
        customColor: settings.reticleCustomColor,
        opacity: settings.reticleOpacity,
        tipContact: isPressed,
        pressure: isPressed ? pressure : 0.0,
        tiltXDeg: 20.0,
        tiltYDeg: -14.0,
      );
      return;
    }

    paintReticle(
      canvas: canvas,
      center: Offset(size.width * 0.25, size.height * 0.44),
      colorScheme: colorScheme,
      style: settings.reticleStyle,
      size: settings.reticleSize,
      colorMode: settings.reticleColorMode,
      customColor: settings.reticleCustomColor,
      opacity: settings.reticleOpacity,
      tipContact: false,
      pressure: 0.0,
      tiltXDeg: 18.0,
      tiltYDeg: -12.0,
      hoverDistance: 0.2,
    );

    paintReticle(
      canvas: canvas,
      center: Offset(size.width * 0.75, size.height * 0.44),
      colorScheme: colorScheme,
      style: settings.reticleStyle,
      size: settings.reticleSize,
      colorMode: settings.reticleColorMode,
      customColor: settings.reticleCustomColor,
      opacity: settings.reticleOpacity,
      tipContact: true,
      pressure: 0.72,
      tiltXDeg: 24.0,
      tiltYDeg: 16.0,
      hoverDistance: 0.0,
    );
  }

  @override
  bool shouldRepaint(_ReticlePreviewPainter oldDelegate) {
    return oldDelegate.colorScheme != colorScheme ||
        oldDelegate.settings != settings ||
        oldDelegate.hasBackground != hasBackground ||
        oldDelegate.pointerPosition != pointerPosition ||
        oldDelegate.isPressed != isPressed ||
        oldDelegate.pressure != pressure;
  }
}
