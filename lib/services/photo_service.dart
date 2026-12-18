import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

enum PhotoStatus { ok, cancelled, denied, permanentlyDenied }

class PhotoResult {
  final PhotoStatus status;

  /// Set only when [status] is [PhotoStatus.ok].
  final String? path;

  const PhotoResult(this.status, [this.path]);
}

/// Camera / gallery access (LAB 13): runtime camera permission + image_picker.
class PhotoService {
  const PhotoService();

  static bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<PhotoResult> pick(ImageSource source) async {
    try {
      // permission_handler does not exist on web: the browser asks itself.
      if (source == ImageSource.camera && _isMobile) {
        final status = await ph.Permission.camera.request();
        if (status.isPermanentlyDenied) {
          return const PhotoResult(PhotoStatus.permanentlyDenied);
        }
        if (!status.isGranted) return const PhotoResult(PhotoStatus.denied);
      }
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80, // JPEG quality: smaller file
        maxWidth: 1600, // scale down big camera pictures
        maxHeight: 1600,
        // Main (back) camera. In a phone browser this opens the phone's own
        // camera app (<input capture="environment">).
        preferredCameraDevice: CameraDevice.rear,
      );
      if (file == null) return const PhotoResult(PhotoStatus.cancelled);
      return PhotoResult(PhotoStatus.ok, await _keep(file));
    } catch (_) {
      // e.g. a camera error or a platform exception: treat as denied
      return const PhotoResult(PhotoStatus.denied);
    }
  }

  /// The picker returns a file in the CACHE folder, which the OS may clear.
  /// On Android / iOS copy it to the documents folder; on web keep the url.
  Future<String> _keep(XFile file) async {
    if (kIsWeb) {
      // A blob: url dies on page reload; a data: url can be saved.
      final bytes = await file.readAsBytes();
      final type = file.mimeType ?? 'image/jpeg';
      return 'data:$type;base64,${base64Encode(bytes)}';
    }
    if (!_isMobile) return file.path;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/journal');
    if (!await dir.exists()) await dir.create(recursive: true);
    final target = '${dir.path}/${DateTime.now().microsecondsSinceEpoch}.jpg';
    await File(file.path).copy(target);
    return target;
  }

  /// Deletes a picture that [pick] copied into the app's own `journal`
  /// folder (a discarded draft, a deleted diary entry). Without this every
  /// photo would stay on the phone forever.
  ///
  /// Anything outside that folder (a data: url on web, a gallery file on
  /// desktop) is never touched. Errors are swallowed: a file that cannot be
  /// deleted must never break the journal.
  Future<void> delete(String path) async {
    if (kIsWeb || !_isMobile || path.startsWith('data:')) return;
    try {
      final docs = await getApplicationDocumentsDirectory();
      if (!path.startsWith('${docs.path}/journal/')) return;
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('PhotoService.delete failed: ${e.runtimeType}');
    }
  }

  /// Opens the settings page of the app ("Don't ask again" recovery).
  Future<bool> openSettings() async {
    try {
      return await ph.openAppSettings();
    } catch (_) {
      return false;
    }
  }
}
