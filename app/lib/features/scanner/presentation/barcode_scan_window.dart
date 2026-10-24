import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum BarcodeScanWindowLayout { standard, compact, cameraFirst }

Rect calculateBarcodeScanWindow(
  Size viewport, {
  required BarcodeScanWindowLayout layout,
}) {
  switch (layout) {
    case BarcodeScanWindowLayout.cameraFirst:
      final width = math.min(
        360.0,
        math.min(viewport.width - 32, viewport.width * 0.86),
      );
      final safeWidth = math.max(0.0, width);
      final height = safeWidth * 0.58;
      return Rect.fromLTWH(
        (viewport.width - safeWidth) / 2,
        viewport.height * 0.22,
        safeWidth,
        height,
      );
    case BarcodeScanWindowLayout.compact:
      return Rect.fromCenter(
        center: viewport.center(Offset.zero),
        width: viewport.width * 0.78,
        height: 92,
      );
    case BarcodeScanWindowLayout.standard:
      return Rect.fromCenter(
        center: viewport.center(Offset.zero),
        width: viewport.width * 0.78,
        height: viewport.height * 0.34,
      );
  }
}
