import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../models/upad_settings.dart';
import '../protocol/upad_protocol.dart';
import '../services/host_server.dart';
import '../services/pencil_bridge.dart';

class PencilLiveState extends ChangeNotifier {
  double xNorm = 0.5;
  double yNorm = 0.5;
  double pressure = 0.0;
  double tiltXDeg = 0.0;
  double tiltYDeg = 0.0;
  double hoverDistance = 0.0;
  double rollDeg = 0.0;
  bool inRange = false;
  bool tipContact = false;
  bool eraserActive = false;
  bool penButton1 = false;
  bool penButton2 = false;

  void notifyChanged() => notifyListeners();
}

class DrawingArea extends StatefulWidget {
  const DrawingArea({
    super.key,
    required this.settings,
    required this.server,
    required this.bridge,
    required this.liveState,
  });

  final UpadSettings settings;
  final HostServer server;
  final PencilBridge bridge;
  final PencilLiveState liveState;

  @override
  State<DrawingArea> createState() => _DrawingAreaState();
}

class _DrawingAreaState extends State<DrawingArea> {
  StreamSubscription<NativePencilEvent>? _nativeSub;
  Timer? _doubleTapPulseTimer;
  bool _doubleTapEraser = false;
  bool _doubleTapBtn1 = false;
  bool _doubleTapBtn2 = false;
  bool _squeezeEraser = false;
  bool _squeezeBtn1 = false;
  bool _squeezeBtn2 = false;
  double _nativeRollDeg = 0.0;
  double _nativeHoverZ = 0.0;
  bool _hasHoverInput = false;
  Size _lastCanvasSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _nativeSub = widget.bridge.events().listen(_handleNativeEvent);
  }

  @override
  void dispose() {
    _doubleTapPulseTimer?.cancel();
    _nativeSub?.cancel();
    super.dispose();
  }

  void _handleNativeEvent(NativePencilEvent event) {
    switch (event) {
      case PencilDoubleTapEvent():
        _triggerAction(widget.settings.doubleTapAction, isToggle: true);
      case PencilSqueezeEvent(:final phase, :final rollDeg, :final zOffset):
        if (rollDeg != null) {
          _nativeRollDeg = _normalizeRoll(rollDeg);
        }
        if (zOffset != null) {
          _nativeHoverZ = zOffset.clamp(0.0, 1.0);
        }
        final active = phase == 'began' || phase == 'changed';
        _setSqueezeAction(widget.settings.squeezeAction, active);
      case PencilPoseEvent(:final rollDeg, :final zOffset, :final inRange):
        _nativeRollDeg = _normalizeRoll(rollDeg);
        _nativeHoverZ = zOffset.clamp(0.0, 1.0);
        if (inRange) {
          _hasHoverInput = true;
        }
        widget.liveState.rollDeg = _nativeRollDeg;
        if (!inRange &&
            !widget.liveState.tipContact &&
            widget.liveState.inRange) {
          _sendProximityLeave();
        } else {
          widget.liveState.notifyChanged();
        }
    }
  }

  double _normalizeRoll(double deg) {
    var d = deg % 360.0;
    if (d > 180.0) {
      d -= 360.0;
    } else if (d < -180.0) {
      d += 360.0;
    }
    return d;
  }

  void _triggerAction(PencilGestureAction action, {required bool isToggle}) {
    switch (action) {
      case PencilGestureAction.disabled:
        return;
      case PencilGestureAction.toggleEraser:
        _doubleTapEraser = !_doubleTapEraser;
        _emitCurrentState();
      case PencilGestureAction.penButton1:
        if (isToggle) {
          _pulseButton(buttonIndex: 1);
        }
      case PencilGestureAction.penButton2:
        if (isToggle) {
          _pulseButton(buttonIndex: 2);
        }
    }
  }

  void _pulseButton({required int buttonIndex}) {
    _doubleTapPulseTimer?.cancel();
    if (buttonIndex == 1) {
      _doubleTapBtn1 = true;
      _doubleTapBtn2 = false;
    } else {
      _doubleTapBtn1 = false;
      _doubleTapBtn2 = true;
    }
    _emitCurrentState();
    _doubleTapPulseTimer = Timer(Durations.short3, () {
      _doubleTapBtn1 = false;
      _doubleTapBtn2 = false;
      _emitCurrentState();
    });
  }

  void _setSqueezeAction(PencilGestureAction action, bool active) {
    switch (action) {
      case PencilGestureAction.disabled:
        _squeezeEraser = false;
        _squeezeBtn1 = false;
        _squeezeBtn2 = false;
      case PencilGestureAction.toggleEraser:
        if (active && !_squeezeEraser) {
          _doubleTapEraser = !_doubleTapEraser;
        }
        _squeezeEraser = active;
        _squeezeBtn1 = false;
        _squeezeBtn2 = false;
      case PencilGestureAction.penButton1:
        _squeezeBtn1 = active;
        _squeezeBtn2 = false;
      case PencilGestureAction.penButton2:
        _squeezeBtn1 = false;
        _squeezeBtn2 = active;
    }
    _emitCurrentState();
  }

  bool _isStylus(PointerEvent event) {
    return event.kind == PointerDeviceKind.stylus ||
        event.kind == PointerDeviceKind.invertedStylus;
  }

  double? _syncedAspectRatio() {
    final ratio = widget.server.hostStatus?.activeAspectRatio;
    if (ratio == null || !ratio.isFinite || ratio <= 0) {
      return null;
    }
    return ratio;
  }

  Rect _activeRectFor(Size size, double? syncedAspect) {
    if (widget.settings.fillDrawingArea ||
        syncedAspect == null ||
        size.width <= 0 ||
        size.height <= 0) {
      return Offset.zero & size;
    }
    final viewAspect = size.width / size.height;
    if (viewAspect > syncedAspect) {
      final width = size.height * syncedAspect;
      final left = (size.width - width) / 2.0;
      return Rect.fromLTWH(left, 0, width, size.height);
    }
    final height = size.width / syncedAspect;
    final top = (size.height - height) / 2.0;
    return Rect.fromLTWH(0, top, size.width, height);
  }

  void _handlePointer(
    PointerEvent event, {
    required bool isContact,
    required bool isLeave,
  }) {
    if (!_isStylus(event)) {
      return;
    }

    final activeRect = _activeRectFor(_lastCanvasSize, _syncedAspectRatio());
    if (activeRect.width <= 0 || activeRect.height <= 0) {
      if (isLeave) {
        _sendProximityLeave();
      }
      return;
    }

    final xNorm =
        ((event.localPosition.dx - activeRect.left) / activeRect.width).clamp(
          0.0,
          1.0,
        );
    final yNorm =
        ((event.localPosition.dy - activeRect.top) / activeRect.height).clamp(
          0.0,
          1.0,
        );

    if (isLeave) {
      widget.liveState
        ..xNorm = xNorm
        ..yNorm = yNorm;
      _sendProximityLeave();
      return;
    }

    final double rawPressure;
    if (isContact) {
      final span = event.pressureMax - event.pressureMin;
      final normalized = span > 0
          ? ((event.pressure - event.pressureMin) / span).clamp(0.0, 1.0)
          : event.pressure.clamp(0.0, 1.0);
      rawPressure = widget.settings.applyPressureCurve(normalized);
    } else {
      rawPressure = 0.0;
    }

    final tiltDeg = event.tilt * 180.0 / math.pi;
    final tiltXDeg = tiltDeg * math.sin(event.orientation);
    final tiltYDeg = -tiltDeg * math.cos(event.orientation);

    final double hoverDist;
    if (isContact) {
      hoverDist = 0.0;
    } else if (_nativeHoverZ > 0.0) {
      hoverDist = _nativeHoverZ;
    } else if (event.distanceMax > 0) {
      hoverDist = (event.distance / event.distanceMax).clamp(0.0, 1.0);
    } else {
      hoverDist = event.distance.clamp(0.0, 1.0);
    }

    final invertedEraser = event.kind == PointerDeviceKind.invertedStylus;
    final eraser = invertedEraser || _doubleTapEraser;
    final btn1 =
        _doubleTapBtn1 ||
        _squeezeBtn1 ||
        ((event.buttons & kSecondaryStylusButton) != 0);
    final btn2 =
        _doubleTapBtn2 ||
        _squeezeBtn2 ||
        ((event.buttons & kTertiaryButton) != 0);

    widget.liveState
      ..xNorm = xNorm
      ..yNorm = yNorm
      ..pressure = rawPressure
      ..tiltXDeg = tiltXDeg
      ..tiltYDeg = tiltYDeg
      ..hoverDistance = hoverDist
      ..rollDeg = _nativeRollDeg
      ..inRange = true
      ..tipContact = isContact
      ..eraserActive = eraser
      ..penButton1 = btn1
      ..penButton2 = btn2
      ..notifyChanged();

    _emitCurrentState();
  }

  void _emitCurrentState() {
    final s = widget.liveState;
    if (!s.inRange) {
      return;
    }
    var flags = UpadProtocol.flagInRange;
    if (s.tipContact) {
      flags |= UpadProtocol.flagTipContact;
    }
    if (s.eraserActive) {
      flags |= UpadProtocol.flagEraser;
    }
    if (s.penButton1) {
      flags |= UpadProtocol.flagPenButton1;
    }
    if (s.penButton2) {
      flags |= UpadProtocol.flagPenButton2;
    }
    widget.server.sendPencilReport(
      xNorm: s.xNorm,
      yNorm: s.yNorm,
      pressure: s.pressure,
      tiltXDeg: s.tiltXDeg,
      tiltYDeg: s.tiltYDeg,
      hoverDistance: s.hoverDistance,
      rollDeg: s.rollDeg,
      flags: flags,
    );
  }

  void _sendProximityLeave() {
    widget.liveState
      ..inRange = false
      ..tipContact = false
      ..pressure = 0.0
      ..notifyChanged();

    widget.server.sendPencilReport(
      xNorm: widget.liveState.xNorm,
      yNorm: widget.liveState.yNorm,
      pressure: 0.0,
      tiltXDeg: 0.0,
      tiltYDeg: 0.0,
      hoverDistance: 0.0,
      rollDeg: 0.0,
      flags: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: widget.server,
        builder: (context, _) {
          final syncedAspect = _syncedAspectRatio();
          return LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              _lastCanvasSize = size;
              final activeRect = _activeRectFor(size, syncedAspect);
              if (size.height > 0) {
                widget.server.updateDeviceMetadata(
                  deviceName: 'iPad',
                  aspectRatio: activeRect.width / activeRect.height,
                );
              }

              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerHover: (e) {
                  _hasHoverInput = true;
                  _handlePointer(e, isContact: false, isLeave: false);
                },
                onPointerDown: (e) =>
                    _handlePointer(e, isContact: true, isLeave: false),
                onPointerMove: (e) =>
                    _handlePointer(e, isContact: true, isLeave: false),
                onPointerUp: (e) {
                  _handlePointer(e, isContact: false, isLeave: !_hasHoverInput);
                },
                onPointerCancel: (e) =>
                    _handlePointer(e, isContact: false, isLeave: true),
                child: MouseRegion(
                  onExit: (e) {
                    if (_isStylus(e)) {
                      _sendProximityLeave();
                    }
                  },
                  child: CustomPaint(
                    painter: _CanvasPainter(
                      colorScheme: colorScheme,
                      liveState: widget.liveState,
                      activeRect: activeRect,
                      showAreaOutline: widget.settings.showAreaOutline,
                      showReticle: widget.settings.showCursorReticle,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter({
    required this.colorScheme,
    required this.liveState,
    required this.activeRect,
    required this.showAreaOutline,
    required this.showReticle,
  }) : super(repaint: liveState);

  final ColorScheme colorScheme;
  final PencilLiveState liveState;
  final Rect activeRect;
  final bool showAreaOutline;
  final bool showReticle;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = colorScheme.surfaceContainerLowest;
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (showAreaOutline && activeRect != (Offset.zero & size)) {
      final activeBg = Paint()..color = colorScheme.surface;
      canvas.drawRect(activeRect, activeBg);
      final framePaint = Paint()
        ..color = colorScheme.outlineVariant
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRect(activeRect, framePaint);
    }

    if (!showReticle || !liveState.inRange) {
      return;
    }

    final center = Offset(
      activeRect.left + liveState.xNorm * activeRect.width,
      activeRect.top + liveState.yNorm * activeRect.height,
    );
    final accent = liveState.eraserActive
        ? colorScheme.tertiary
        : colorScheme.primary;

    final outerRadius = 12.0 + (1.0 - liveState.hoverDistance) * 8.0;
    final outerPaint = Paint()
      ..color = liveState.tipContact ? accent : colorScheme.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, outerRadius, outerPaint);

    final tiltOffset = Offset(
      (liveState.tiltXDeg / 90.0) * outerRadius,
      (liveState.tiltYDeg / 90.0) * outerRadius,
    );
    final tiltPaint = Paint()
      ..color = colorScheme.onSurfaceVariant
      ..strokeWidth = 1.0;
    canvas.drawLine(center, center + tiltOffset, tiltPaint);

    if (liveState.tipContact) {
      final dotRadius = 2.0 + liveState.pressure * 8.0;
      final dotPaint = Paint()..color = accent;
      canvas.drawCircle(center, dotRadius, dotPaint);
    } else {
      final dotPaint = Paint()..color = colorScheme.onSurfaceVariant;
      canvas.drawCircle(center, 2.0, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_CanvasPainter oldDelegate) {
    return oldDelegate.colorScheme != colorScheme ||
        oldDelegate.activeRect != activeRect ||
        oldDelegate.showAreaOutline != showAreaOutline ||
        oldDelegate.showReticle != showReticle ||
        oldDelegate.liveState != liveState;
  }
}
