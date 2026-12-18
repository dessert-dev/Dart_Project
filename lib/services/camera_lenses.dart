import 'package:camera/camera.dart';

/// What a browser camera is, read from its direction and its label.
enum LensKind {
  front,

  /// The normal back camera ("1x").
  main,

  /// The 0.5x back camera.
  ultraWide,
  telephoto,

  /// iPhone "Back Dual / Triple Camera": a virtual device that changes lenses
  /// by itself. Never chosen on purpose.
  virtual,
}

/// The cameras of the device and the rules of the camera screen: which one
/// to start with, where "flip" goes and which zoom buttons to show.
///
/// A phone browser lists EVERY lens as its own camera (iPhone: "Front
/// Camera", "Back Camera", "Back Ultra Wide Camera", "Back Triple Camera",
/// ...). Cycling through that list meant several taps before the front
/// camera came up, so flip goes straight front <-> back instead.
///
/// Labels are translated by the phone, so English and Russian words are
/// checked. A lens that is not recognised counts as a normal camera.
class CameraLenses {
  final List<CameraDescription> cameras;

  const CameraLenses(this.cameras);

  /// Digital zoom limit: past 4x the picture is only blurry pixels.
  static const maxDigitalZoom = 4.0;

  /// Hardware zoom limit, even if the browser allows more.
  static const maxHardwareZoom = 10.0;

  static LensKind kindOf(CameraDescription camera) {
    if (camera.lensDirection == CameraLensDirection.front) {
      return LensKind.front;
    }
    final label = camera.name.toLowerCase();
    bool has(List<String> words) => words.any(label.contains);
    if (has(const ['dual', 'triple', 'двойн', 'тройн'])) {
      return LensKind.virtual;
    }
    if (has(const [
      'ultra wide',
      'ultra-wide',
      'ultrawide',
      'сверхширок',
      'ультрашир',
    ])) {
      return LensKind.ultraWide;
    }
    if (has(const ['telephoto', 'телефото', 'телеобъектив'])) {
      return LensKind.telephoto;
    }
    return LensKind.main;
  }

  LensKind kindAt(int index) => kindOf(cameras[index]);

  bool get isEmpty => cameras.isEmpty;

  int? _firstWhere(bool Function(CameraDescription c) test) {
    final i = cameras.indexWhere(test);
    return i == -1 ? null : i;
  }

  /// Start camera: the normal back camera; on a laptop the webcam.
  int get mainIndex =>
      _firstWhere(
        (c) =>
            c.lensDirection == CameraLensDirection.back &&
            kindOf(c) == LensKind.main,
      ) ??
      _firstWhere((c) => c.lensDirection == CameraLensDirection.back) ??
      _firstWhere((c) => c.lensDirection != CameraLensDirection.front) ??
      0;

  int? get frontIndex =>
      _firstWhere((c) => c.lensDirection == CameraLensDirection.front);

  int? get ultraWideIndex => _firstWhere(
        (c) =>
            c.lensDirection == CameraLensDirection.back &&
            kindOf(c) == LensKind.ultraWide,
      );

  bool get canFlip => cameras.length > 1;

  /// One tap = the other side. Front -> the normal back camera, any back
  /// lens -> the front camera. Without a front camera (two webcams on a
  /// laptop) it simply goes to the next one.
  int flipTarget(int current) {
    if (cameras.length < 2) return current;
    final front = frontIndex;
    if (kindAt(current) == LensKind.front) return mainIndex;
    if (front != null) return front;
    return (current + 1) % cameras.length;
  }

  /// Zoom the user sees for this lens: the ultra wide lens starts at 0.5x.
  static double lensBase(LensKind kind) =>
      kind == LensKind.ultraWide ? 0.5 : 1.0;

  /// Zoom buttons for the current lens, like the system camera.
  ///
  /// [minZoom] below 1 = the browser zooms out by itself (some Android
  /// phones: zoom 0.6 is the ultra wide lens); then that is the wide button.
  List<double> presetsFor(int current, {double minZoom = 1}) {
    final kind = kindAt(current);
    if (kind == LensKind.front) return const [1, 2];
    final double? wide = ultraWideIndex != null
        ? 0.5
        : (minZoom < 0.95 ? (minZoom * 10).ceil() / 10 : null);
    return [if (wide != null) wide, 1, 2];
  }

  /// The button that lights up for zoom [shown]: the biggest one that is
  /// not above it (1.7x lights up "1", like on an iPhone).
  static double activePreset(List<double> presets, double shown) {
    var active = presets.first;
    for (final p in presets) {
      if (p <= shown + 0.01) active = p;
    }
    return active;
  }

  /// "0.5×", "1×", "1.7×", "2×".
  static String label(double zoom) {
    final rounded = (zoom * 10).round() / 10;
    final text = rounded == rounded.roundToDouble()
        ? rounded.toStringAsFixed(0)
        : rounded.toStringAsFixed(1);
    return '$text×';
  }
}

/// Which lens and zoom to use after a zoom button or a pinch.
class LensChoice {
  final int index;

  /// Zoom inside that lens (1 = no zoom).
  final double zoom;

  const LensChoice(this.index, this.zoom);

  @override
  bool operator ==(Object other) =>
      other is LensChoice && other.index == index && other.zoom == zoom;

  @override
  int get hashCode => Object.hash(index, zoom);

  @override
  String toString() => 'LensChoice($index, $zoom)';
}

extension CameraLensesZoom on CameraLenses {
  /// Where a wanted zoom [shown] (what the user sees: 0.5, 1, 2, 1.7 ...)
  /// should be taken from, starting at lens [current].
  ///
  /// * below 1x on a back camera -> the ultra wide lens, if there is one;
  /// * 1x and more while on the ultra wide lens -> back to the normal lens;
  /// * otherwise the same lens with zoom = shown / lens base, never below
  ///   [minZoom] (1, or less when the browser can zoom out by itself).
  LensChoice choose(int current, double shown, {double minZoom = 1}) {
    final kind = kindAt(current);
    final ultra = ultraWideIndex;
    if (kind != LensKind.front && ultra != null) {
      if (shown < 0.95 && kind != LensKind.ultraWide && minZoom >= 0.95) {
        return LensChoice(ultra, 1);
      }
      if (shown >= 1 && kind == LensKind.ultraWide) {
        return LensChoice(mainIndex, shown);
      }
    }
    final base = CameraLenses.lensBase(kind);
    final zoom = shown / base;
    return LensChoice(current, zoom < minZoom ? minZoom : zoom);
  }
}
