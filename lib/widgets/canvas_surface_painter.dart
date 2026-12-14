import 'package:material_ui/material_ui.dart';

import '../models/upad_settings.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_builder.dart';

void paintCanvasSurface({
  required Canvas canvas,
  required Size size,
  required Rect activeRect,
  required ColorScheme colorScheme,
  required UpadSettings settings,
  required bool hasBackground,
}) {
  final outerRadius = Radius.circular(settings.cornerRadius);
  final activeRRect = RRect.fromRectAndRadius(activeRect, outerRadius);

  if (!hasBackground) {
    final bgColor = resolveCanvasFillColor(colorScheme, settings);
    canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);
    if (settings.showAreaOutline && activeRect != (Offset.zero & size)) {
      final activeBg = resolveActiveSurfaceColor(colorScheme, settings);
      canvas.drawRRect(activeRRect, Paint()..color = activeBg);
    }
  }

  if (settings.canvasGridStyle != CanvasGridStyle.none) {
    _paintGrid(
      canvas: canvas,
      activeRect: activeRect,
      clipRRect: activeRRect,
      colorScheme: colorScheme,
      gridStyle: settings.canvasGridStyle,
    );
  }

  if (settings.showAreaOutline) {
    final stroke = settings.outlineWidth;
    final insetRect = activeRect.deflate(stroke / 2);
    if (insetRect.width > 0 && insetRect.height > 0) {
      final insetRadius = Radius.circular(
        (settings.cornerRadius - stroke / 2).clamp(0.0, 32.0),
      );
      final framePaint = Paint()
        ..color = hasBackground
            ? colorScheme.outline
            : colorScheme.outlineVariant
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke;
      canvas.drawRRect(
        RRect.fromRectAndRadius(insetRect, insetRadius),
        framePaint,
      );
    }
  }
}

void _paintGrid({
  required Canvas canvas,
  required Rect activeRect,
  required RRect clipRRect,
  required ColorScheme colorScheme,
  required CanvasGridStyle gridStyle,
}) {
  canvas.save();
  canvas.clipRRect(clipRRect);
  const step = AppSpacing.xxl;

  if (gridStyle == CanvasGridStyle.lines) {
    final linePaint = Paint()
      ..color = colorScheme.outlineVariant.withValues(alpha: 0.35)
      ..strokeWidth = 1.0;
    for (var x = activeRect.left + step; x < activeRect.right; x += step) {
      canvas.drawLine(
        Offset(x, activeRect.top),
        Offset(x, activeRect.bottom),
        linePaint,
      );
    }
    for (var y = activeRect.top + step; y < activeRect.bottom; y += step) {
      canvas.drawLine(
        Offset(activeRect.left, y),
        Offset(activeRect.right, y),
        linePaint,
      );
    }
  } else if (gridStyle == CanvasGridStyle.dots) {
    final dotPaint = Paint()
      ..color = colorScheme.outlineVariant.withValues(alpha: 0.55);
    for (var x = activeRect.left + step; x < activeRect.right; x += step) {
      for (var y = activeRect.top + step; y < activeRect.bottom; y += step) {
        canvas.drawCircle(Offset(x, y), 1.25, dotPaint);
      }
    }
  }

  canvas.restore();
}
