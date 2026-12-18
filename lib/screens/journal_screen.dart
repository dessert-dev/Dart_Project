import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/journal_entry.dart';
import '../providers/journal_provider.dart';
import '../services/location_service.dart';
import '../services/photo_service.dart';
import '../utils/date_format.dart';
import '../utils/snackbar.dart';
import '../widgets/clear_all.dart';
import '../widgets/journal_photo.dart';
import '../widgets/swipe_delete_background.dart';
import 'photo_viewer_screen.dart';
import 'web_camera_screen.dart';

/// LAB 13: photo journal. Take / pick a photo, fetch GPS, write a caption and
/// save the entry to the diary below. One scrollable list for the whole screen.
class JournalScreen extends StatefulWidget {
  /// Injectable for tests (fakes); the real plugins by default.
  final LocationService locationService;
  final PhotoService photoService;

  const JournalScreen({
    super.key,
    this.locationService = const LocationService(),
    this.photoService = const PhotoService(),
  });

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  final _captionController = TextEditingController();

  // the draft (cleared after "Save Entry")
  String? _photoPath;
  GeoFix? _fix;
  DateTime? _fixTime;
  bool _fetching = false;

  @override
  void dispose() {
    // Leaving the screen throws the unsaved draft away: delete its file too.
    _discardDraftFile();
    _captionController.dispose();
    super.dispose();
  }

  /// Deletes the file of the draft photo, unless it is about to be [kept]
  /// (Retake returned the very same path).
  void _discardDraftFile({String? kept}) {
    final path = _photoPath;
    if (path != null && path != kept) widget.photoService.delete(path);
  }

  // ---------------------------------------------------------------- helpers

  /// "Open settings" dialog for a permission that was denied for good.
  Future<void> _settingsDialog({
    required String title,
    required String message,
    required Future<bool> Function() openSettings,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              openSettings();
            },
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ photo

  Future<void> _pick(ImageSource source) async {
    // In the browser "Take Photo" opens our webcam screen; on Android / iOS
    // image_picker opens the system camera app.
    final result = kIsWeb && source == ImageSource.camera
        ? await _takeWebPhoto()
        : await widget.photoService.pick(source);
    if (!mounted) return; // the screen may be closed while the camera is open
    switch (result.status) {
      case PhotoStatus.ok:
        _discardDraftFile(kept: result.path); // Retake replaces the draft
        setState(() {
          _photoPath = result.path;
          _fix = null;
          _fixTime = DateTime.now();
        });
        await _fetchLocation(); // automatically tag the new photo
      case PhotoStatus.cancelled:
        break; // the user closed the picker: nothing to do
      case PhotoStatus.denied:
        showSnack(context, 'Camera permission denied');
      case PhotoStatus.permanentlyDenied:
        await _settingsDialog(
          title: 'Camera permission needed',
          message: 'Camera access was denied and Android will not ask again. '
              'Open the app settings and allow the camera to take photos.',
          openSettings: widget.photoService.openSettings,
        );
    }
  }

  /// Drops the draft photo (and its location) without saving anything.
  void _removePhoto() {
    _discardDraftFile();
    setState(() {
      _photoPath = null;
      _fix = null;
      _fixTime = null;
    });
  }

  Future<PhotoResult> _takeWebPhoto() async {
    final url = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const WebCameraScreen()),
    );
    return url == null
        ? const PhotoResult(PhotoStatus.cancelled)
        : PhotoResult(PhotoStatus.ok, url);
  }

  // --------------------------------------------------------------- location

  Future<void> _fetchLocation() async {
    if (_fetching) return;
    setState(() => _fetching = true);
    LocationFailure? failure;
    try {
      final fix = await widget.locationService.fetch();
      if (!mounted) return;
      setState(() {
        _fix = fix;
        _fixTime = DateTime.now();
      });
    } on LocationException catch (e) {
      failure = e.reason;
    } catch (_) {
      failure = LocationFailure.other;
    }
    if (!mounted) return;
    // spinner off BEFORE a dialog opens (it must not spin behind it)
    setState(() => _fetching = false);
    if (failure == null) return;
    switch (failure) {
      case LocationFailure.serviceDisabled:
        showSnack(
          context,
          'Location services are off. Turn on GPS.',
          actionLabel: 'Settings',
          onAction: widget.locationService.openLocationSettings,
        );
      case LocationFailure.denied:
        showSnack(context, 'Location permission denied');
      case LocationFailure.deniedForever:
        await _settingsDialog(
          title: 'Location permission needed',
          message: 'Location access was denied and will not be requested '
              'again. Open the app settings and allow location to tag '
              'your photos.',
          openSettings: widget.locationService.openAppSettings,
        );
      case LocationFailure.timeout:
      case LocationFailure.other:
        showSnack(context, 'Could not get location');
    }
  }

  // ------------------------------------------------------------------- diary

  void _save() {
    final caption = _captionController.text.trim();
    final path = _photoPath;
    if (path == null) return;
    if (caption.isEmpty) {
      showSnack(context, 'Write a caption first');
      return;
    }
    final now = DateTime.now();
    context.read<JournalProvider>().add(
          JournalEntry(
            id: '${now.microsecondsSinceEpoch}',
            imagePath: path,
            caption: caption,
            latitude: _fix?.latitude,
            longitude: _fix?.longitude,
            accuracy: _fix?.accuracy,
            createdAt: now,
          ),
        );
    FocusScope.of(context).unfocus();
    _captionController.clear();
    setState(() {
      _photoPath = null;
      _fix = null;
      _fixTime = null;
    });
    showSnack(context, 'Entry saved');
  }

  void _delete(JournalEntry entry) {
    final journal = context.read<JournalProvider>();
    final removed = journal.remove(entry.id);
    if (removed == null) return;
    final photos = widget.photoService; // the screen may be gone later
    showSnack(
      context,
      'Entry deleted',
      actionLabel: 'UNDO',
      onAction: () => journal.restore(removed.entry, removed.index),
    ).closed.then((_) {
      // UNDO is no longer possible: delete the photo file for good, unless
      // the entry came back (UNDO pressed).
      final restored = journal.entries.any((e) => e.id == entry.id);
      if (!restored) photos.delete(entry.imagePath);
    });
  }

  /// Asks first (Cancel / Clear); UNDO brings the entries back. The photo
  /// files are deleted only when UNDO is no longer possible.
  Future<void> _clearAll() async {
    final journal = context.read<JournalProvider>();
    final count = journal.entries.length;
    final ok = await confirmClearAll(
      context,
      title: 'Clear the photo journal?',
      message: count == 1
          ? 'Your entry and its photo will be deleted.'
          : 'All $count entries and their photos will be deleted.',
      icon: Icons.photo_library_outlined,
      confirmKey: const ValueKey('confirmClearJournal'),
    );
    if (!ok || !mounted) return;
    final old = journal.clear();
    final photos = widget.photoService; // the screen may be gone later
    showSnack(
      context,
      'Photo journal cleared',
      actionLabel: 'UNDO',
      onAction: () => journal.restoreAll(old),
    ).closed.then((_) {
      final back = {for (final e in journal.entries) e.id};
      for (final e in old) {
        if (!back.contains(e.id)) photos.delete(e.imagePath);
      }
    });
  }

  // ------------------------------------------------------------------- build

  static String _coords(JournalEntry e) => PhotoViewerScreen.coordsText(e);

  /// Full screen; its trash button closes it with true = delete the entry.
  Future<void> _openPhoto(JournalEntry entry) async {
    final delete = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => PhotoViewerScreen(entry: entry),
      ),
    );
    if (delete == true && mounted) _delete(entry);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final entries = context.watch<JournalProvider>().entries;

    return Scaffold(
      appBar: AppBar(title: const Text('Photo Journal')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ----- header -----
                Card(
                  margin: EdgeInsets.zero,
                  color: scheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.photo_camera, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Bean & Brew Photo Journal',
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ----- photo preview -----
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: ClipRRect(
                    key: const ValueKey('photoPreview'),
                    borderRadius: BorderRadius.circular(16),
                    child: _photoPath == null
                        ? ColoredBox(
                            color: scheme.surfaceContainerHighest,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.photo_camera_outlined,
                                    size: 48,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No photo yet',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              JournalPhoto(path: _photoPath!),
                              // Retake / remove the draft photo.
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Row(
                                  children: [
                                    IconButton.filledTonal(
                                      key: const ValueKey('retakePhoto'),
                                      tooltip: 'Retake',
                                      onPressed: () =>
                                          _pick(ImageSource.camera),
                                      icon: const Icon(Icons.refresh),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton.filledTonal(
                                      key: const ValueKey('removePhoto'),
                                      tooltip: 'Remove photo',
                                      onPressed: _removePhoto,
                                      icon: const Icon(Icons.close),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 12),

                // ----- location panel -----
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: scheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _locationPanel(textTheme, scheme),
                  ),
                ),
                const SizedBox(height: 12),

                // ----- buttons -----
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('takePhotoButton'),
                        onPressed: () => _pick(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera),
                        label: const Text('Take Photo'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('pickGalleryButton'),
                        onPressed: () => _pick(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library),
                        label: const Text('Pick Gallery'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const ValueKey('fetchGpsButton'),
                  onPressed: _fetching ? null : _fetchLocation,
                  icon: const Icon(Icons.my_location),
                  label: const Text('Fetch Current GPS Location'),
                ),
                const SizedBox(height: 16),

                // ----- caption + save -----
                TextField(
                  key: const ValueKey('captionField'),
                  controller: _captionController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  decoration: const InputDecoration(
                    labelText: 'Caption',
                    prefixIcon: Icon(Icons.edit_note),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  key: const ValueKey('saveEntryButton'),
                  onPressed: _photoPath == null ? null : _save,
                  child: const Text('Save Entry to Diary'),
                ),
                const Divider(height: 32),

                // ----- diary feed: "Diary ...... [Clear All]" -----
                SectionHeader(
                  'Diary',
                  onClearAll: entries.isEmpty ? null : _clearAll,
                ),
                if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No entries yet',
                        style: textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else
                  for (final entry in entries)
                    Dismissible(
                      key: ValueKey(entry.id),
                      direction: DismissDirection.endToStart,
                      background: SwipeDeleteBackground(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onDismissed: (_) => _delete(entry),
                      child: Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        elevation: 0,
                        color: scheme.surfaceContainerHighest,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: ValueKey('openEntry_${entry.id}'),
                          onTap: () => _openPhoto(entry), // full screen
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 64,
                                  height: 64,
                                  child: Hero(
                                    tag: PhotoViewerScreen.heroTag(entry),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child:
                                          JournalPhoto(path: entry.imagePath),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.caption,
                                        style: textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        _coords(entry),
                                        style: textTheme.bodySmall,
                                      ),
                                      Text(
                                        formatDateTime(
                                          entry.createdAt,
                                        ),
                                        style: textTheme.bodySmall?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: ValueKey('deleteEntry_${entry.id}'),
                                  tooltip: 'Delete entry',
                                  onPressed: () => _delete(entry),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                if (entries.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Tap a photo to open it. Swipe left or tap the trash '
                    'can to delete it.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _locationPanel(TextTheme textTheme, ColorScheme scheme) {
    if (_fetching) {
      return Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Getting location…', style: textTheme.bodyMedium),
          ),
        ],
      );
    }
    final fix = _fix;
    if (fix == null) {
      return Row(
        children: [
          Icon(Icons.location_off_outlined, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Location not fetched',
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
    }
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 84,
                child: Text(label, style: textTheme.labelLarge),
              ),
              Expanded(child: Text(value, style: textTheme.bodyMedium)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row('Latitude', fix.latitude.toStringAsFixed(6)),
        row('Longitude', fix.longitude.toStringAsFixed(6)),
        row('Accuracy', '±${fix.accuracy.round()} m'),
        if (fix.altitude != null) row('Altitude', '${fix.altitude!.round()} m'),
        if (_fixTime != null) row('Time', formatDateTime(_fixTime!)),
      ],
    );
  }
}
