import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/screens/web_camera_screen.dart';

CameraDescription _cam(String name, CameraLensDirection direction) =>
    CameraDescription(
      name: name,
      lensDirection: direction,
      sensorOrientation: 0,
    );

void main() {
  group('WebCameraScreen.preferredIndex', () {
    test('a phone (front listed first) starts with the back camera', () {
      final cameras = [
        _cam('front', CameraLensDirection.front),
        _cam('back', CameraLensDirection.back),
      ];
      expect(WebCameraScreen.preferredIndex(cameras), 1);
    });

    test('a laptop webcam (no back camera) is used as it is', () {
      final cameras = [_cam('webcam', CameraLensDirection.external)];
      expect(WebCameraScreen.preferredIndex(cameras), 0);
    });

    test('the first back camera wins when there are several', () {
      final cameras = [
        _cam('front', CameraLensDirection.front),
        _cam('back wide', CameraLensDirection.back),
        _cam('back ultra wide', CameraLensDirection.back),
      ];
      expect(WebCameraScreen.preferredIndex(cameras), 1);
    });
  });
}
