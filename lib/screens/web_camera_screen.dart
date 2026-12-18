import 'dart:convert';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/camera_lenses.dart';
import '../services/image_crop.dart';

/// LAB 13 in the browser: `image_picker` cannot switch on a webcam in desktop
/// Chrome (it only opens a file chooser). This screen shows a live camera
/// preview with the `camera` package (browser getUserMedia) and takes a photo.
///
/// Works like the system camera app:
/// * starts with the normal back camera (a laptop: its webcam);
/// * the flip button goes front <-> back in ONE tap;
/// * pinch to zoom, or the 0.5x / 1x / 2x buttons. 0.5x is the ultra wide
///   lens (when the phone gives it to the browser). The browser's own zoom
///   is used when it has one, otherwise the middle of the picture is
///   enlarged (digital zoom) and the saved photo is cropped the same way.
///
/// Flow: live preview -> shutter -> review the shot -> "Retake" or
/// "Use photo". The back arrow (top left) cancels at any time.
///
/// Returns the photo as a `data:` url (so it survives a page reload when the
/// journal is saved), or null when the user cancels.
///
/// The Android / iOS app never opens this screen: there the system camera
/// app is used, with all its lenses and zoom.
class WebCameraScreen extends StatefulWidget {
  const WebCameraScreen({super.key});

  @override
  State<WebCameraScreen> createState() => _WebCameraScreenState();

  /// Index of the camera to start with: the normal BACK camera (a phone
  /// browser lists the front camera first, so `cameras.first` always opened
  /// the selfie camera), otherwise the first one (a laptop webcam).
  @visibleForTesting
  static int preferredIndex(List<CameraDescription> cameras) =>
      CameraLenses(cameras).mainIndex;
}

class _WebCameraScreenState extends State<WebCameraScreen> {
  CameraController? _controller;
  String? _error;
  bool _taking = false;
  bool _switching = false;

  CameraLenses _lenses = const CameraLenses([]);
  int _cameraIndex = 0;

  /// Zoom inside the current lens (1 = none).
  double _zoom = 1;

  /// Zoom range the browser supports for this lens; null = digital zoom.
  ({double min, double max})? _hardwareZoom;

  // Pinch: the zoom the user saw when the fingers went down, and the zoom
  // they ask for now (may need another lens, decided when they let go).
  double _pinchStart = 1;
  double? _pinchWanted;

  // Hardware zoom calls are sent one at a time, the newest value wins.
  bool _zoomBusy = false;
  double? _zoomPending;

  /// Half turns of the flip icon (it spins on every flip).
  double _flipTurns = 0;

  /// The photo being reviewed (data: url); null while the live preview shows.
  String? _shot;

  LensKind get _kind =>
      _lenses.isEmpty ? LensKind.main : _lenses.kindAt(_cameraIndex);

  /// The zoom the user sees: 0.5x on the ultra wide lens at zoom 1.
  double get _shown => CameraLenses.lensBase(_kind) * _zoom;

  double get _minZoom {
    final hw = _hardwareZoom;
    return hw == null ? 1 : hw.min.clamp(0.5, 1).toDouble();
  }

  double get _maxZoom {
    final hw = _hardwareZoom;
    return hw == null
        ? CameraLenses.maxDigitalZoom
        : math.min(hw.max, CameraLenses.maxHardwareZoom);
  }

  /// The part of the zoom done by enlarging the picture (1 = none).
  double get _digitalZoom => _hardwareZoom == null ? _zoom : 1;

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
      _lenses = CameraLenses(cameras);
      final error = await _start(_lenses.mainIndex);
      if (error != null) _fail(error);
    } catch (_) {
      _fail('Could not open the camera.');
    }
  }

  /// Opens camera [index] (the old one must be released already) and
  /// zooms to [zoom]. Returns an error text, or null when it works.
  Future<String?> _start(int index, {double zoom = 1}) async {
    CameraController? opening; // kept outside try: freed if initialize fails
    try {
      final controller = opening = CameraController(
        _lenses.cameras[index],
        ResolutionPreset.high, // 1280x720: enough for the journal, not huge
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return null;
      }
      final hardware = await _readHardwareZoom(controller);
      setState(() {
        _controller = controller;
        _cameraIndex = index;
        _hardwareZoom = hardware;
        _zoom = 1;
      });
      if ((zoom - 1).abs() > 0.01) _applyZoom(zoom);
      return null;
    } on CameraException catch (e) {
      await _release(opening);
      // camera_web codes: CameraAccessDenied, cameraPermission, ...
      final code = e.code.toLowerCase();
      return code.contains('denied') || code.contains('permission')
          ? 'Camera access is blocked. Allow the camera for this site in the '
              'browser settings and try again.'
          : 'Could not open the camera (${e.code}).';
    } catch (_) {
      await _release(opening);
      return 'Could not open the camera.';
    }
  }

  /// The browser's own zoom range, or null when it has none (most laptop
  /// webcams, some phones): then the digital zoom is used.
  Future<({double min, double max})?> _readHardwareZoom(
    CameraController controller,
  ) async {
    try {
      final min = await controller.getMinZoomLevel();
      final max = await controller.getMaxZoomLevel();
      if (max - min < 0.1) return null;
      return (min: min, max: max);
    } catch (_) {
      return null;
    }
  }

  /// Another camera: stop the old stream first (a phone cannot run two
  /// cameras at once). If the new one fails, go back to the old one.
  Future<void> _switchTo(int index, {double zoom = 1}) async {
    if (_switching || _taking || index == _cameraIndex) return;
    final previous = _cameraIndex;
    final old = _controller;
    setState(() {
      _switching = true;
      _controller = null;
    });
    await _release(old);
    final error = await _start(index, zoom: zoom);
    if (error != null && mounted) {
      final back = await _start(previous);
      if (back != null) {
        _fail(back);
      } else {
        _snack('This camera could not be opened');
      }
    }
    if (mounted) setState(() => _switching = false);
  }

  void _flip() {
    if (!_lenses.canFlip) return;
    setState(() => _flipTurns += 0.5);
    _switchTo(_lenses.flipTarget(_cameraIndex));
  }

  /// A zoom button: 0.5x / 1x / 2x (changes the lens when needed).
  void _selectZoom(double shown) {
    final choice = _lenses.choose(_cameraIndex, shown, minZoom: _minZoom);
    if (choice.index != _cameraIndex) {
      _switchTo(choice.index, zoom: choice.zoom);
    } else {
      _applyZoom(choice.zoom);
    }
  }

  /// Zoom inside the current lens, kept in the allowed range.
  void _applyZoom(double zoom) {
    final value = zoom.clamp(_minZoom, _maxZoom).toDouble();
    if ((value - _zoom).abs() < 0.001) return;
    setState(() => _zoom = value);
    if (_hardwareZoom != null) _sendHardwareZoom(value);
  }

  Future<void> _sendHardwareZoom(double zoom) async {
    _zoomPending = zoom;
    if (_zoomBusy) return;
    _zoomBusy = true;
    try {
      while (_zoomPending != null) {
        final next = _zoomPending!;
        _zoomPending = null;
        await _controller?.setZoomLevel(next);
      }
    } catch (_) {
      // The browser refused after all: zoom digitally from now on.
      _zoomPending = null;
      if (mounted) setState(() => _hardwareZoom = null);
    } finally {
      _zoomBusy = false;
    }
  }

  void _onPinchStart(ScaleStartDetails details) {
    _pinchStart = _shown;
    _pinchWanted = null;
  }

  void _onPinchUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount < 2 || _switching || _shot != null) return;
    final wanted = _pinchStart * details.scale;
    _pinchWanted = wanted;
    // While the fingers move: zoom inside this lens only (no black flash).
    _applyZoom(wanted / CameraLenses.lensBase(_kind));
  }

  /// Fingers up: below 1x -> ultra wide lens, 1x and more on the ultra
  /// wide lens -> back to the normal lens (like the system camera).
  void _onPinchEnd(ScaleEndDetails details) {
    final wanted = _pinchWanted;
    _pinchWanted = null;
    if (wanted == null) return;
    final choice = _lenses.choose(_cameraIndex, wanted, minZoom: _minZoom);
    if (choice.index != _cameraIndex) {
      _switchTo(choice.index, zoom: choice.zoom);
    }
  }

  /// Switches the camera off (best effort).
  Future<void> _release(CameraController? controller) async {
    try {
      await controller?.dispose();
    } catch (_) {}
  }

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _take() async {
    final controller = _controller;
    if (controller == null || _taking || _switching) return;
    setState(() => _taking = true);
    try {
      final file = await controller.takePicture();
      var bytes = await file.readAsBytes();
      var type = file.mimeType ?? 'image/jpeg';
      // Digital zoom: keep exactly the part the preview showed.
      final digital = _digitalZoom;
      if (digital > 1.01) {
        bytes = await cropCenter(bytes, digital);
        type = 'image/jpeg';
      }
      if (!mounted) return;
      setState(() {
        _shot = 'data:$type;base64,${base64Encode(bytes)}';
        _taking = false;
      });
      await _safely(controller.pausePreview); // freeze while reviewing
    } catch (_) {
      if (!mounted) return;
      setState(() => _taking = false);
      _snack('Could not take the photo');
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
    _controller?.dispose(); // switches the camera off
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
            const Icon(
              Icons.no_photography_outlined,
              size: 56,
              color: Colors.white70,
            ),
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
      final presets = _lenses.presetsFor(_cameraIndex, minZoom: _minZoom);
      body = GestureDetector(
        onScaleStart: _onPinchStart,
        onScaleUpdate: _onPinchUpdate,
        onScaleEnd: _onPinchEnd,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            // The live <video> stays mounted the whole time: if it is removed
            // from the page the browser pauses it and "Retake" shows black.
            // The shot is drawn ON TOP of it while reviewing.
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRect(
                  child: Transform.scale(
                    scale: _digitalZoom,
                    child: CameraPreview(controller),
                  ),
                ),
                if (shot != null)
                  Image.memory(
                    Uri.parse(shot).data!.contentAsBytes(),
                    key: const ValueKey('shotPreview'),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  )
                else
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 12,
                    child: Center(
                      child: _ZoomBar(
                        presets: presets,
                        shown: _shown,
                        onSelect: _switching ? null : _selectZoom,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        // The app theme gives titles a dark color: white on this black bar.
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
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
          child: shot == null ? _cameraControls() : _reviewControls(),
        ),
      ),
    );
  }

  /// Live preview: the shutter in the middle, the flip button on the right
  /// (only when there is another camera). Cancel is the back arrow.
  Widget _cameraControls() {
    if (_lenses.isEmpty || _error != null) return const SizedBox(height: 96);
    final ready = _controller != null && !_switching;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        const SizedBox(width: 56),
        _ShutterButton(
          busy: _taking,
          onPressed: ready && !_taking ? _take : null,
        ),
        SizedBox(
          width: 56,
          height: 56,
          child: _lenses.canFlip
              ? IconButton(
                  key: const ValueKey('flipCamera'),
                  tooltip: 'Switch camera',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white24,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.white10,
                    disabledForegroundColor: Colors.white38,
                  ),
                  onPressed: ready && !_taking ? _flip : null,
                  icon: AnimatedRotation(
                    turns: _flipTurns,
                    duration: const Duration(milliseconds: 350),
                    child: const Icon(Icons.flip_camera_ios_outlined, size: 28),
                  ),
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

/// White ring with a white disc inside, like the system camera.
class _ShutterButton extends StatelessWidget {
  final bool busy;
  final VoidCallback? onPressed;

  const _ShutterButton({required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Take photo',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          key: const ValueKey('shutterButton'),
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Container(
            width: 78,
            height: 78,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color:
                    onPressed == null && !busy ? Colors.white38 : Colors.white,
              ),
              child: busy
                  ? const Padding(
                      padding: EdgeInsets.all(18),
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: Colors.black54,
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// "0.5  [1×]  2" on a dark pill over the preview. The active button shows
/// the live zoom ("1.7×") in yellow, the others their own value.
class _ZoomBar extends StatelessWidget {
  final List<double> presets;
  final double shown;
  final ValueChanged<double>? onSelect;

  const _ZoomBar({
    required this.presets,
    required this.shown,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final active = CameraLenses.activePreset(presets, shown);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final preset in presets)
            _ZoomChip(
              key: ValueKey('zoom_$preset'),
              text: preset == active
                  ? CameraLenses.label(shown)
                  : CameraLenses.label(preset).replaceAll('×', ''),
              selected: preset == active,
              tooltip: 'Zoom ${CameraLenses.label(preset)}',
              onTap: onSelect == null ? null : () => onSelect!(preset),
            ),
        ],
      ),
    );
  }
}

class _ZoomChip extends StatelessWidget {
  final String text;
  final bool selected;
  final String tooltip;
  final VoidCallback? onTap;

  const _ZoomChip({
    super.key,
    required this.text,
    required this.selected,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final size = selected ? 40.0 : 32.0;
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: Colors.black.withValues(alpha: selected ? 0.55 : 0.3),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: size,
              height: size,
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: selected ? const Color(0xFFFFD60A) : Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: selected ? 13 : 12,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
