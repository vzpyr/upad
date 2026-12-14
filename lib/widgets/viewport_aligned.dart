import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

class ViewportAligned extends SingleChildRenderObjectWidget {
  const ViewportAligned({
    super.key,
    required this.viewportKey,
    required this.viewportSize,
    super.child,
  });

  final GlobalKey viewportKey;
  final Size viewportSize;

  @override
  RenderViewportAligned createRenderObject(BuildContext context) {
    return RenderViewportAligned(
      viewportKey: viewportKey,
      viewportSize: viewportSize,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderViewportAligned renderObject,
  ) {
    renderObject
      ..viewportKey = viewportKey
      ..viewportSize = viewportSize;
  }
}

class RenderViewportAligned extends RenderProxyBox {
  RenderViewportAligned({
    required GlobalKey viewportKey,
    required Size viewportSize,
  }) : _viewportKey = viewportKey,
       _viewportSize = viewportSize;

  GlobalKey _viewportKey;
  Size _viewportSize;

  set viewportKey(GlobalKey value) {
    if (_viewportKey == value) {
      return;
    }
    _viewportKey = value;
    markNeedsPaint();
  }

  set viewportSize(Size value) {
    if (_viewportSize == value) {
      return;
    }
    _viewportSize = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final c = child;
    if (c != null) {
      final target = _viewportSize.isEmpty ? size : _viewportSize;
      c.layout(BoxConstraints.tight(target));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) {
      return;
    }
    final ancestor = _viewportKey.currentContext?.findRenderObject();
    var delta = Offset.zero;
    if (ancestor != null && ancestor.attached) {
      delta = localToGlobal(Offset.zero, ancestor: ancestor);
    }
    context.paintChild(c, offset - delta);
  }
}
