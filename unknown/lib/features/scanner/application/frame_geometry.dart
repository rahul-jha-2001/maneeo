import 'dart:math' as math;
import 'dart:ui';

/// Size of a camera frame once it is rotated upright. ML Kit reports boxes in
/// that upright space.
Size uprightSize(Size frame, int sensorOrientation) =>
    sensorOrientation == 90 || sensorOrientation == 270
    ? Size(frame.height, frame.width)
    : frame;

/// Maps a box in the upright frame to the widget showing it with cover fit
/// (scaled to fill, the overflow cropped equally on both sides).
Rect mapToViewport(Rect box, {required Size upright, required Size viewport}) {
  final scale = math.max(
    viewport.width / upright.width,
    viewport.height / upright.height,
  );
  final dx = (viewport.width - upright.width * scale) / 2;
  final dy = (viewport.height - upright.height * scale) / 2;
  return Rect.fromLTRB(
    box.left * scale + dx,
    box.top * scale + dy,
    box.right * scale + dx,
    box.bottom * scale + dy,
  );
}

/// Whether a detected object is the one the cashier is aiming at: its centre is
/// inside the aim window, or it covers at least [minShare] of that window.
bool objectInAim(Rect object, Rect aim, {double minShare = 0.25}) {
  if (aim.contains(object.center)) return true;
  final overlap = object.intersect(aim);
  if (overlap.isEmpty) return false;
  return overlap.width * overlap.height >= minShare * aim.width * aim.height;
}
