import 'dart:async';

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/screens/web_camera_screen.dart';

/// Pretend camera hardware: records which camera was opened and which zoom
/// was asked for. [zoomRange] null = the browser has no zoom of its own.
class FakeCameraPlatform extends CameraPlatform {
  final List<CameraDescription> cameras;
  final (double, double)? zoomRange;

  final opened = <String>[];
  final zoomCalls = <double>[];
  final _initialized = StreamController<CameraInitializedEvent>.broadcast();
  int _nextId = 1;

  FakeCameraPlatform(this.cameras, {this.zoomRange});

  @override
  Future<List<CameraDescription>> availableCameras() async => cameras;

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings? mediaSettings,
  ) async {
    opened.add(cameraDescription.name);
    return _nextId++;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _initialized.stream.where((e) => e.cameraId == cameraId);

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      StreamController<CameraErrorEvent>().stream; // never fires

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {
    scheduleMicrotask(
      () => _initialized.add(
        CameraInitializedEvent(
          cameraId,
          1280,
          720,
          ExposureMode.auto,
          false,
          FocusMode.auto,
          false,
        ),
      ),
    );
  }

  @override
  Widget buildPreview(int cameraId) =>
      ColoredBox(key: ValueKey('preview_$cameraId'), color: Colors.blueGrey);

  @override
  Future<void> dispose(int cameraId) async {}

  @override
  Future<double> getMinZoomLevel(int cameraId) async {
    final range = zoomRange;
    if (range == null) {
      throw CameraException('zoomLevelNotSupported', 'no zoom');
    }
    return range.$1;
  }

  @override
  Future<double> getMaxZoomLevel(int cameraId) async {
    final range = zoomRange;
    if (range == null) {
      throw CameraException('zoomLevelNotSupported', 'no zoom');
    }
    return range.$2;
  }

  @override
  Future<void> setZoomLevel(int cameraId, double zoom) async {
    zoomCalls.add(zoom);
  }
}

CameraDescription _cam(String name, CameraLensDirection direction) =>
    CameraDescription(
        name: name, lensDirection: direction, sensorOrientation: 0);

/// Safari on an iPhone: every lens is its own camera.
final _iphone = [
  _cam('Front Camera', CameraLensDirection.front),
  _cam('Back Camera', CameraLensDirection.back),
  _cam('Back Dual Wide Camera', CameraLensDirection.back),
  _cam('Back Ultra Wide Camera', CameraLensDirection.back),
  _cam('Back Triple Camera', CameraLensDirection.back),
];

Future<FakeCameraPlatform> _open(
  WidgetTester tester,
  List<CameraDescription> cameras, {
  (double, double)? zoomRange,
}) async {
  final fake = FakeCameraPlatform(cameras, zoomRange: zoomRange);
  CameraPlatform.instance = fake;
  await tester.pumpWidget(const MaterialApp(home: WebCameraScreen()));
  await tester.pumpAndSettle();
  return fake;
}

/// The digital zoom of the preview (1 = none).
double _previewScale(WidgetTester tester) {
  final transform = tester.widget<Transform>(
    find
        .ancestor(
          of: find.byType(CameraPreview),
          matching: find.byType(Transform),
        )
        .first,
  );
  return transform.transform.getMaxScaleOnAxis();
}

void main() {
  testWidgets('starts with the normal back camera and zoom buttons', (
    tester,
  ) async {
    final fake = await _open(tester, _iphone);
    expect(fake.opened, ['Back Camera']);
    expect(find.byKey(const ValueKey('zoom_0.5')), findsOneWidget);
    expect(find.byKey(const ValueKey('zoom_1.0')), findsOneWidget);
    expect(find.byKey(const ValueKey('zoom_2.0')), findsOneWidget);
    expect(find.text('1×'), findsOneWidget);
  });

  testWidgets('flip: front in ONE tap, back in one more', (tester) async {
    final fake = await _open(tester, _iphone);

    await tester.tap(find.byKey(const ValueKey('flipCamera')));
    await tester.pumpAndSettle();
    expect(fake.opened.last, 'Front Camera');
    // The front camera has no 0.5x.
    expect(find.byKey(const ValueKey('zoom_0.5')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('flipCamera')));
    await tester.pumpAndSettle();
    expect(fake.opened.last, 'Back Camera');
    expect(fake.opened, ['Back Camera', 'Front Camera', 'Back Camera']);
  });

  testWidgets('0.5 opens the ultra wide lens, 2 goes back and zooms', (
    tester,
  ) async {
    final fake = await _open(tester, _iphone);

    await tester.tap(find.byKey(const ValueKey('zoom_0.5')));
    await tester.pumpAndSettle();
    expect(fake.opened.last, 'Back Ultra Wide Camera');
    expect(find.text('0.5×'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('zoom_2.0')));
    await tester.pumpAndSettle();
    expect(fake.opened.last, 'Back Camera');
    expect(find.text('2×'), findsOneWidget);
    // No zoom in this browser: the preview is enlarged instead.
    expect(_previewScale(tester), closeTo(2, 0.01));
  });

  testWidgets('browser zoom is used when the browser has it', (tester) async {
    final fake = await _open(tester, _iphone, zoomRange: (1, 10));

    await tester.tap(find.byKey(const ValueKey('zoom_2.0')));
    await tester.pumpAndSettle();
    expect(fake.zoomCalls, [2]);
    expect(_previewScale(tester), closeTo(1, 0.01)); // no digital zoom
  });

  testWidgets('pinch zooms in, pinch out below 1x opens the ultra wide', (
    tester,
  ) async {
    final fake = await _open(tester, _iphone);
    final center = tester.getCenter(find.byType(CameraPreview));

    // Fingers 40 px apart -> 100 px apart: zoom x2.5.
    var a = await tester.startGesture(center - const Offset(20, 0));
    var b = await tester.startGesture(center + const Offset(20, 0));
    await a.moveTo(center - const Offset(50, 0));
    await b.moveTo(center + const Offset(50, 0));
    await tester.pump();
    expect(_previewScale(tester), greaterThan(2));
    expect(find.text('2.5×'), findsOneWidget);
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(fake.opened, ['Back Camera']); // same lens

    // Back to 1x with the button, then pinch out (fingers come together).
    await tester.tap(find.byKey(const ValueKey('zoom_1.0')));
    await tester.pumpAndSettle();
    a = await tester.startGesture(center - const Offset(60, 0));
    b = await tester.startGesture(center + const Offset(60, 0));
    await a.moveTo(center - const Offset(25, 0));
    await b.moveTo(center + const Offset(25, 0));
    await tester.pump();
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(fake.opened.last, 'Back Ultra Wide Camera');
    expect(find.text('0.5×'), findsOneWidget);
  });

  testWidgets('a laptop webcam: no flip button, zoom 1 and 2 only', (
    tester,
  ) async {
    await _open(tester, [
      _cam('Integrated Webcam', CameraLensDirection.external),
    ]);
    expect(find.byKey(const ValueKey('flipCamera')), findsNothing);
    expect(find.byKey(const ValueKey('zoom_0.5')), findsNothing);
    expect(find.byKey(const ValueKey('zoom_2.0')), findsOneWidget);
  });

  testWidgets('no camera at all: a clear message', (tester) async {
    await _open(tester, const []);
    expect(find.text('No camera found on this device.'), findsOneWidget);
  });
}
