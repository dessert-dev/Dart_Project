import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// LAB 13 in the browser: `image_picker` cannot switch on a webcam in desktop
/// Chrome (it only opens a file chooser). This screen shows a live camera
/// preview with the `camera` package (browser getUserMedia) and takes a photo.
/// On a phone it starts with the back camera; the flip button switches.
///
/// Flow: live preview -> shutter -> review the shot -> "Retake" or
/// "Use photo". The back arrow (top left) cancels at any time.
///
/// Returns the photo as a `data:` url (so it survives a page reload when the
/// journal is saved), or null when the user cancels.
class WebCameraScreen extends StatefulWidget {
  const WebCameraScreen({super.key});

  @override
  State<WebCameraScreen> createState() => _WebCameraScreenState();

  /// Index of the camera to start with: the BACK camera when there is one
  /// (a phone browser lists the front camera first, so `cameras.first`
  /// always opened the selfie camera), otherwise the first one (a laptop
  /// webcam).
  @visibleForTesting
  static int preferredIndex(List<CameraDescription> cameras) {
    final back = cameras.indexWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
    );
    return back == -1 ? 0 : back;
  }
}

class _WebCameraScreenState extends State<WebCameraScreen> {
  CameraController? _controller;
  String? _error;
  bool _taking = false;
  bool _switching = false;

  /// All cameras of the device and the one in use (flip button).
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;

  /// The photo being reviewed (data: url); null while the live preview shows.
  String? _shot;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      // The browser shows its own "Allow camera?" prompt here.
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _fail('No camera found on this device.');
        return;
      }
      _cameras = cameras;
      await _start(WebCameraScreen.preferredIndex(cameras));
    } catch (_) {
      _fail('Could not open the camera.');
    }
  }

  /// Front <-> back. The old stream is stopped first: a phone cannot run
  /// two cameras at once.
  Future<void> _flip() async {
    if (_cameras.length < 2 || _switching || _taking) return;
    setState(() => _switching = true);
    final old = _controller;
    setState(() => _controller = null);
    await _release(old);
    await _start((_cameraIndex + 1) % _cameras.length);
    if (mounted) setState(() => _switching = false);
  }

  Future<void> _start(int index) async {
    CameraController? opening; // kept outside try: freed if initialize fails
    try {
      final controller = opening = CameraController(
        _cameras[index],
        ResolutionPreset.high, // 1280x720: enough for the journal, not huge
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _cameraIndex = index;
      });
    } on CameraException catch (e) {
      await _release(opening);
      // camera_web codes: CameraAccessDenied, cameraPermission, ...
      final code = e.code.toLowerCase();
      _fail(code.contains('denied') || code.contains('permission')
          ? 'Camera access is blocked. Click the camera icon in the address '
              'bar, allow the camera and try again.'
          : 'Could not open the camera (${e.code}).');
    } catch (_) {
      await _release(opening);
      _fail('Could not open the camera.');
    }
  }

  /// Switches the webcam off after a failed start (best effort).
  Future<void> _release(CameraController? controller) async {
    try {
      await controller?.dispose();
    } catch (_) {}
  }

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _take() async {
    final controller = _controller;
    if (controller == null || _taking) return;
    setState(() => _taking = true);
    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      final type = file.mimeType ?? 'image/jpeg';
      if (!mounted) return;
      setState(() {
        _shot = 'data:$type;base64,${base64Encode(bytes)}';
        _taking = false;
      });
      await _safely(controller.pausePreview); // freeze while reviewing
    } catch (_) {
      if (!mounted) return;
      setState(() => _taking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not take the photo')),
      );
    }
  }

  /// Back to the live preview: start the video again.
  Future<void> _retake() async {
    setState(() => _shot = null);
    final controller = _controller;
    if (controller != null) await _safely(controller.resumePreview);
  }

  Future<void> _safely(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // pause / resume are best effort: the photo itself is already taken
    }
  }

  void _use() => Navigator.pop(context, _shot);

  void _cancel() => Navigator.pop(context);

  @override
  void dispose() {
    _controller?.dispose(); // switches the webcam off
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final shot = _shot;
    final Widget body;
    if (_error != null) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined,
                size: 56, color: Colors.white70),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
      );
    } else if (controller == null) {
      body = const CircularProgressIndicator(color: Colors.white);
    } else {
      body = ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          // The live <video> stays mounted the whole time: if it is removed
          // from the page the browser pauses it and "Retake" shows black.
          // The shot is drawn ON TOP of it while reviewing.
          child: Stack(
            fit: StackFit.expand,
            children: [
              CameraPreview(controller),
              if (shot != null)
                Image.memory(
                  Uri.parse(shot).data!.contentAsBytes(),
                  key: const ValueKey('shotPreview'),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        // "Back" in the top-left corner = cancel, like in other apps.
        leading: IconButton(
          key: const ValueKey('cancelCamera'),
          tooltip: 'Cancel',
          onPressed: _cancel,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(shot == null ? 'Take Photo' : 'Review Photo'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Padding(padding: const EdgeInsets.all(16), child: body),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: shot == null ? _cameraControls(controller) : _reviewControls(),
        ),
      ),
    );
  }

  /// Live preview: the shutter in the middle, the flip button on the right
  /// (only when the device has more than one camera), like the system
  /// camera app. Cancel is the back arrow.
  Widget _cameraControls(CameraController? controller) {
    if (controller == null) return const SizedBox(height: 96);
    final canFlip = _cameras.length > 1;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        const SizedBox(width: 56),
        FloatingActionButton.large(
          key: const ValueKey('shutterButton'),
          tooltip: 'Take photo',
          onPressed: _taking ? null : _take,
          child: _taking
              ? const CircularProgressIndicator()
              : const Icon(Icons.camera_alt),
        ),
        SizedBox(
          width: 56,
          child: canFlip
              ? IconButton.filledTonal(
                  key: const ValueKey('flipCamera'),
                  tooltip: 'Switch camera',
                  iconSize: 28,
                  onPressed: _switching || _taking ? null : _flip,
                  icon: const Icon(Icons.flip_camera_ios_outlined),
                )
              : null,
        ),
      ],
    );
  }

  /// After the shot: Retake | Use photo.
  Widget _reviewControls() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey('retakeButton'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white54),
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _retake,
            icon: const Icon(Icons.refresh),
            label: const Text('Retake'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            key: const ValueKey('usePhotoButton'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _use,
            icon: const Icon(Icons.check),
            label: const Text('Use photo'),
          ),
        ),
      ],
    );
  }
}
