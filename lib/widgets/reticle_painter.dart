import 'package:material_ui/material_ui.dart';

import '../models/upad_settings.dart';

double reticleSizeScale(ReticleSize size) {
  switch (size) {
    case ReticleSize.small:
      return 0.7;
    case ReticleSize.medium:
      return 1.0;
    case ReticleSize.large:
      return 1.45;
  }
}

Color resolveReticleAccent({
  required ColorScheme colorScheme,
  required ReticleColorMode colorMode,
  required Color customColor,
  bool eraserActive = false,
}) {
  if (eraserActive) {
    return colorMode == ReticleColorMode.tertiary
        ? colorScheme.primary
        : colorScheme.tertiary;
  }
  switch (colorMode) {
    case ReticleColorMode.accent:
      return colorScheme.primary;
    case ReticleColorMode.contrast:
      return colorScheme.onSurface;
    case ReticleColorMode.tertiary:
      return colorScheme.tertiary;
    case ReticleColorMode.custom:
      return customColor;
  }
}

void paintReticle({
  required Canvas canvas,
  required Offset center,
  required ColorScheme colorScheme,
  required ReticleStyle style,
  required ReticleSize size,
  required ReticleColorMode colorMode,
  required Color customColor,
  double opacity = 1.0,
  bool tipContact = false,
  bool eraserActive = false,
  double pressure = 0.0,
  double tiltXDeg = 0.0,
  double tiltYDeg = 0.0,
  double hoverDistance = 0.0,
  double extraScale = 1.0,
}) {
  final rawAccent = resolveReticleAccent(
    colorScheme: colorScheme,
    colorMode: colorMode,
    customColor: customColor,
    eraserActive: eraserActive,
  );
  final alpha = opacity.clamp(0.15, 1.0);
  final accent = rawAccent.withValues(alpha: rawAccent.a * alpha);
  final scaledScheme = alpha < 1.0
      ? colorScheme.copyWith(
          outline: colorScheme.outline.withValues(
            alpha: colorScheme.outline.a * alpha,
          ),
          onSurfaceVariant: colorScheme.onSurfaceVariant.withValues(
            alpha: colorScheme.onSurfaceVariant.a * alpha,
          ),
        )
      : colorScheme;
  final scale = reticleSizeScale(size) * extraScale;

  switch (style) {
    case ReticleStyle.standard:
      _paintStandard(
        canvas: canvas,
        center: center,
        colorScheme: scaledScheme,
        accent: accent,
        scale: scale,
        tipContact: tipContact,
        pressure: pressure,
        tiltXDeg: tiltXDeg,
        tiltYDeg: tiltYDeg,
        hoverDistance: hoverDistance,
      );
    case ReticleStyle.dot:
      _paintDot(
        canvas: canvas,
        center: center,
        colorScheme: scaledScheme,
        accent: accent,
        scale: scale,
        tipContact: tipContact,
        pressure: pressure,
      );
    case ReticleStyle.glowingDot:
      _paintGlowingDot(
        canvas: canvas,
        center: center,
        accent: accent,
        scale: scale,
        tipContact: tipContact,
        pressure: pressure,
      );
    case ReticleStyle.laserPointer:
      _paintLaserPointer(
        canvas: canvas,
        center: center,
        accent: accent,
        scale: scale,
        tipContact: tipContact,
        pressure: pressure,
      );
    case ReticleStyle.crosshair:
      _paintCrosshair(
        canvas: canvas,
        center: center,
        colorScheme: scaledScheme,
        accent: accent,
        scale: scale,
        tipContact: tipContact,
      );
    case ReticleStyle.crossRing:
      _paintCrossRing(
        canvas: canvas,
        center: center,
        accent: accent,
        scale: scale,
        tipContact: tipContact,
        pressure: pressure,
      );
    case ReticleStyle.ring:
      _paintRing(
        canvas: canvas,
        center: center,
        colorScheme: scaledScheme,
        accent: accent,
        scale: scale,
        tipContact: tipContact,
        pressure: pressure,
      );
  }
}

void _paintStandard({
  required Canvas canvas,
  required Offset center,
  required ColorScheme colorScheme,
  required Color accent,
  required double scale,
  required bool tipContact,
  required double pressure,
  required double tiltXDeg,
  required double tiltYDeg,
  required double hoverDistance,
}) {
  final outerRadius = (12.0 + (1.0 - hoverDistance) * 8.0) * scale;
  final outerPaint = Paint()
    ..color = tipContact ? accent : colorScheme.outline
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  canvas.drawCircle(center, outerRadius, outerPaint);

  final tiltOffset = Offset(
    (tiltXDeg / 90.0) * outerRadius,
    (tiltYDeg / 90.0) * outerRadius,
  );
  final tiltPaint = Paint()
    ..color = colorScheme.onSurfaceVariant
    ..strokeWidth = 1.0;
  canvas.drawLine(center, center + tiltOffset, tiltPaint);

  final dotRadius = tipContact ? (2.0 + pressure * 8.0) * scale : 2.0 * scale;
  final dotPaint = Paint()
    ..color = tipContact ? accent : colorScheme.onSurfaceVariant;
  canvas.drawCircle(center, dotRadius, dotPaint);
}

void _paintDot({
  required Canvas canvas,
  required Offset center,
  required ColorScheme colorScheme,
  required Color accent,
  required double scale,
  required bool tipContact,
  required double pressure,
}) {
  final radius = tipContact ? (3.5 + pressure * 6.5) * scale : 3.5 * scale;
  final casingPaint = Paint()
    ..color = colorScheme.surface.withValues(alpha: 0.75)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  canvas.drawCircle(center, radius, casingPaint);
  canvas.drawCircle(center, radius, Paint()..color = accent);
}

void _paintGlowingDot({
  required Canvas canvas,
  required Offset center,
  required Color accent,
  required double scale,
  required bool tipContact,
  required double pressure,
}) {
  final glowRadius = (tipContact ? 14.0 + pressure * 6.0 : 12.0) * scale;
  final glowPaint = Paint()
    ..color = accent.withValues(alpha: tipContact ? 0.65 : 0.45)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8.0 * scale);
  canvas.drawCircle(center, glowRadius, glowPaint);

  final coreRadius = (3.5 + (tipContact ? pressure * 4.5 : 0.0)) * scale;
  canvas.drawCircle(center, coreRadius, Paint()..color = accent);
  canvas.drawCircle(
    center,
    coreRadius * 0.45,
    Paint()..color = Colors.white.withValues(alpha: 0.85),
  );
}

void _paintLaserPointer({
  required Canvas canvas,
  required Offset center,
  required Color accent,
  required double scale,
  required bool tipContact,
  required double pressure,
}) {
  final auraRadius = (18.0 + pressure * 4.0) * scale;
  final auraPaint = Paint()
    ..color = accent.withValues(alpha: 0.3)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10.0 * scale);
  canvas.drawCircle(center, auraRadius, auraPaint);

  final midRadius = (7.5 + (tipContact ? pressure * 3.0 : 0.0)) * scale;
  canvas.drawCircle(
    center,
    midRadius,
    Paint()..color = accent.withValues(alpha: 0.7),
  );

  canvas.drawCircle(
    center,
    3.2 * scale,
    Paint()..color = Colors.white.withValues(alpha: 0.96),
  );

  if (tipContact) {
    final pulsePaint = Paint()
      ..color = accent.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, (10.0 + pressure * 4.0) * scale, pulsePaint);
  }
}

void _paintCrosshair({
  required Canvas canvas,
  required Offset center,
  required ColorScheme colorScheme,
  required Color accent,
  required double scale,
  required bool tipContact,
}) {
  final gap = (tipContact ? 3.0 : 4.5) * scale;
  final arm = 12.0 * scale;
  final casingPaint = Paint()
    ..color = colorScheme.surface.withValues(alpha: 0.7)
    ..strokeWidth = 3.0
    ..strokeCap = StrokeCap.round;
  final linePaint = Paint()
    ..color = accent
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round;

  _drawCardinalTicks(canvas, center, gap, arm, casingPaint);
  _drawCardinalTicks(canvas, center, gap, arm, linePaint);

  if (tipContact) {
    canvas.drawCircle(center, 1.5 * scale, Paint()..color = accent);
  }
}

void _paintCrossRing({
  required Canvas canvas,
  required Offset center,
  required Color accent,
  required double scale,
  required bool tipContact,
  required double pressure,
}) {
  final ringRadius = (9.0 + (tipContact ? pressure * 4.0 : 0.0)) * scale;
  final ringPaint = Paint()
    ..color = accent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  canvas.drawCircle(center, ringRadius, ringPaint);

  final gap = ringRadius + 2.0 * scale;
  final outer = ringRadius + 8.0 * scale;
  final tickPaint = Paint()
    ..color = accent
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round;
  _drawCardinalTicks(canvas, center, gap, outer, tickPaint);

  canvas.drawCircle(center, 1.8 * scale, Paint()..color = accent);
}

void _paintRing({
  required Canvas canvas,
  required Offset center,
  required ColorScheme colorScheme,
  required Color accent,
  required double scale,
  required bool tipContact,
  required double pressure,
}) {
  final radius = (8.0 + (tipContact ? pressure * 8.0 : 0.0)) * scale;
  final casingPaint = Paint()
    ..color = colorScheme.surface.withValues(alpha: 0.65)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.5;
  final ringPaint = Paint()
    ..color = accent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;
  canvas.drawCircle(center, radius, casingPaint);
  canvas.drawCircle(center, radius, ringPaint);
}

void _drawCardinalTicks(
  Canvas canvas,
  Offset center,
  double inner,
  double outer,
  Paint paint,
) {
  canvas.drawLine(
    Offset(center.dx - outer, center.dy),
    Offset(center.dx - inner, center.dy),
    paint,
  );
  canvas.drawLine(
    Offset(center.dx + inner, center.dy),
    Offset(center.dx + outer, center.dy),
    paint,
  );
  canvas.drawLine(
    Offset(center.dx, center.dy - outer),
    Offset(center.dx, center.dy - inner),
    paint,
  );
  canvas.drawLine(
    Offset(center.dx, center.dy + inner),
    Offset(center.dx, center.dy + outer),
    paint,
  );
}

class ReticleGlyphPainter extends CustomPainter {
  const ReticleGlyphPainter({
    required this.style,
    required this.colorScheme,
    required this.colorMode,
    required this.customColor,
  });

  final ReticleStyle style;
  final ColorScheme colorScheme;
  final ReticleColorMode colorMode;
  final Color customColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    paintReticle(
      canvas: canvas,
      center: center,
      colorScheme: colorScheme,
      style: style,
      size: ReticleSize.medium,
      colorMode: colorMode,
      customColor: customColor,
      tipContact: true,
      pressure: 0.5,
      tiltXDeg: 25.0,
      tiltYDeg: -15.0,
      extraScale: 0.45,
    );
  }

  @override
  bool shouldRepaint(ReticleGlyphPainter oldDelegate) {
    return oldDelegate.style != style ||
        oldDelegate.colorScheme != colorScheme ||
        oldDelegate.colorMode != colorMode ||
        oldDelegate.customColor != customColor;
  }
}
