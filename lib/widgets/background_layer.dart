import 'dart:typed_data';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

class BackgroundLayer extends StatelessWidget {
  const BackgroundLayer({
    super.key,
    required this.imageBytes,
    required this.fit,
    this.blur = 0.0,
    this.dim = 0.0,
    this.opacity = 1.0,
  });

  final Uint8List imageBytes;
  final BoxFit fit;
  final double blur;
  final double dim;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    Widget content = Image.memory(imageBytes, fit: fit, gaplessPlayback: true);

    if (blur > 0.0) {
      content = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.mirror,
        ),
        child: content,
      );
    }

    if (dim > 0.0) {
      final scale = (1.0 - dim).clamp(0.0, 1.0);
      content = ColorFiltered(
        colorFilter: ColorFilter.matrix([
          scale,
          0,
          0,
          0,
          0,
          0,
          scale,
          0,
          0,
          0,
          0,
          0,
          scale,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: content,
      );
    }

    if (opacity < 1.0) {
      content = Opacity(opacity: opacity.clamp(0.15, 1.0), child: content);
    }

    return IgnorePointer(
      child: ClipRect(child: SizedBox.expand(child: content)),
    );
  }
}
