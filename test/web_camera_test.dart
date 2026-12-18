import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/screens/web_camera_screen.dart';
import 'package:coffee_house/services/camera_lenses.dart';

CameraDescription _cam(String name, CameraLensDirection direction) =>
    CameraDescription(
      name: name,
      lensDirection: direction,
      sensorOrientation: 0,
    );

const _front = CameraLensDirection.front;
const _back = CameraLensDirection.back;

/// What Safari on an iPhone 15 Pro gives the page (one entry per lens).
final _iphone = [
  _cam('Front Camera', _front), // 0
  _cam('Back Camera', _back), // 1
  _cam('Back Dual Wide Camera', _back), // 2
  _cam('Back Ultra Wide Camera', _back), // 3
  _cam('Back Triple Camera', _back), // 4
  _cam('Back Telephoto Camera', _back), // 5
];

void main() {
  group('WebCameraScreen.preferredIndex', () {
    test('a phone (front listed first) starts with the back camera', () {
      final cameras = [_cam('front', _front), _cam('back', _back)];
      expect(WebCameraScreen.preferredIndex(cameras), 1);
    });

    test('a laptop webcam (no back camera) is used as it is', () {
      final cameras = [_cam('webcam', CameraLensDirection.external)];
      expect(WebCameraScreen.preferredIndex(cameras), 0);
    });

    test('iPhone: the normal back lens, not a virtual or ultra wide one', () {
      final ultraFirst = [
        _cam('Front Camera', _front),
        _cam('Back Triple Camera', _back),
        _cam('Back Ultra Wide Camera', _back),
        _cam('Back Camera', _back),
      ];
      expect(WebCameraScreen.preferredIndex(ultraFirst), 3);
    });
  });

  group('CameraLenses.kindOf', () {
    test('reads English and Russian labels', () {
      LensKind kind(String name, [CameraLensDirection d = _back]) =>
          CameraLenses.kindOf(_cam(name, d));
      expect(kind('Front Camera', _front), LensKind.front);
      expect(kind('Back Camera'), LensKind.main);
      expect(kind('Back Ultra Wide Camera'), LensKind.ultraWide);
      expect(kind('Задняя сверхширокоугольная камера'), LensKind.ultraWide);
      expect(kind('Back Telephoto Camera'), LensKind.telephoto);
      expect(kind('Back Triple Camera'), LensKind.virtual);
      expect(kind('Back Dual Wide Camera'), LensKind.virtual);
      expect(kind('Задняя тройная камера'), LensKind.virtual);
      expect(kind('camera2 0, facing back'), LensKind.main); // Android
    });
  });

  group('flip', () {
    test('ONE tap goes back -> front and front -> back (iPhone list)', () {
      const lenses = CameraLenses([]);
      expect(lenses.canFlip, isFalse);

      final iphone = CameraLenses(_iphone);
      expect(iphone.flipTarget(1), 0); // Back Camera -> Front
      expect(iphone.flipTarget(3), 0); // ultra wide -> Front
      expect(iphone.flipTarget(0), 1); // Front -> normal Back Camera
    });

    test('two webcams without a front camera: next one', () {
      final lenses = CameraLenses([
        _cam('USB cam A', CameraLensDirection.external),
        _cam('USB cam B', CameraLensDirection.external),
      ]);
      expect(lenses.flipTarget(0), 1);
      expect(lenses.flipTarget(1), 0);
    });
  });

  group('zoom buttons', () {
    test('0.5 only when there is an ultra wide lens; front has 1 and 2', () {
      final iphone = CameraLenses(_iphone);
      expect(iphone.presetsFor(1), [0.5, 1, 2]);
      expect(iphone.presetsFor(3), [0.5, 1, 2]);
      expect(iphone.presetsFor(0), [1, 2]);

      final plain = CameraLenses([_cam('front', _front), _cam('back', _back)]);
      expect(plain.presetsFor(1), [1, 2]);
      // The browser itself can zoom out to 0.6 (some Android phones).
      expect(plain.presetsFor(1, minZoom: 0.6), [0.6, 1, 2]);
    });

    test('the active button and its text follow the live zoom', () {
      const presets = [0.5, 1.0, 2.0];
      expect(CameraLenses.activePreset(presets, 0.5), 0.5);
      expect(CameraLenses.activePreset(presets, 1.0), 1.0);
      expect(CameraLenses.activePreset(presets, 1.7), 1.0);
      expect(CameraLenses.activePreset(presets, 3.2), 2.0);
      expect(CameraLenses.label(0.5), '0.5×');
      expect(CameraLenses.label(1), '1×');
      expect(CameraLenses.label(1.66), '1.7×');
      expect(CameraLenses.label(2.0), '2×');
    });
  });

  group('choose lens for a zoom', () {
    final iphone = CameraLenses(_iphone);

    test('0.5x on the normal lens -> the ultra wide lens at zoom 1', () {
      expect(iphone.choose(1, 0.5), const LensChoice(3, 1));
    });

    test('1x and 2x on the ultra wide lens -> back to the normal lens', () {
      expect(iphone.choose(3, 1), const LensChoice(1, 1));
      expect(iphone.choose(3, 2), const LensChoice(1, 2));
    });

    test('pinching on the ultra wide lens below 1x stays on it', () {
      expect(iphone.choose(3, 0.8), const LensChoice(3, 1.6));
    });

    test('same lens otherwise; never below the lowest zoom', () {
      expect(iphone.choose(1, 2), const LensChoice(1, 2));
      expect(iphone.choose(0, 0.5), const LensChoice(0, 1)); // front
      final plain = CameraLenses([_cam('back', _back)]);
      expect(plain.choose(0, 0.5), const LensChoice(0, 1));
      expect(plain.choose(0, 0.6, minZoom: 0.6), const LensChoice(0, 0.6));
    });

    test('browser zoom below 1 wins over switching lenses', () {
      expect(
        iphone.choose(1, 0.6, minZoom: 0.6),
        const LensChoice(1, 0.6),
      );
    });
  });
}
