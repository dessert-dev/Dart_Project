import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/journal_entry.dart';
import '../providers/journal_provider.dart';
import '../services/location_service.dart';
import '../services/photo_service.dart';
import '../utils/snackbar.dart';
import '../widgets/journal_photo.dart';

/// LAB 13: one new journal entry. Camera / gallery photo (80% quality),
/// GPS fix (LocationAccuracy.high, started as soon as the screen opens) and
/// a caption. "Save entry" adds it to the journal and closes the screen.
class NewEntryScreen extends StatefulWidget {
  final LocationService locationService;
  final PhotoService photoService;

  const NewEntryScreen({
    super.key,
    this.locationService = const LocationService(),
    this.photoService = const PhotoService(),
  });

  @override
  State<NewEntryScreen> createState() => _NewEntryScreenState();
}

class _NewEntryScreenState extends State<NewEntryScreen> {
  static const defaultCaption = 'Coffee moment';

  final _caption = TextEditingController();

  String? _photoPath;
  bool _picking = false;

  GeoFix? _fix;
  bool _locating = false;
  LocationFailure? _locationError;

  /// True once the entry is in the journal: its photo must stay.
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    // Start the GPS right away: a fix takes a few seconds, the photo too.
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate());
  }

  @override
  void dispose() {
    // Leaving without saving throws the draft away: delete its file too.
    if (!_saved) _discardDraftFile();
    _caption.dispose();
    super.dispose();
  }

  /// Deletes the file of the draft photo, unless it is about to be [kept]
  /// (Retake returned the very same path).
  void _discardDraftFile({String? kept}) {
    final path = _photoPath;
    if (path != null && path != kept) widget.photoService.delete(path);
  }

  // ------------------------------------------------------------------ photo

  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    setState(() => _picking = true);
    final result = await widget.photoService.pick(source);
    if (!mounted) return; // the screen may be closed while the camera is open
    setState(() => _picking = false);
    switch (result.status) {
      case PhotoStatus.ok:
        _discardDraftFile(kept: result.path); // a new photo replaces the old
        setState(() => _photoPath = result.path);
      case PhotoStatus.cancelled:
        break; // the user closed the camera / gallery: nothing to do
      case PhotoStatus.denied:
        showSnack(context, 'Camera permission is needed to take a photo');
      case PhotoStatus.permanentlyDenied:
        await _openSettingsDialog();
    }
  }

  void _removePhoto() {
    _discardDraftFile();
    setState(() => _photoPath = null);
  }

  /// "Don't ask again" was chosen: only the settings page can help now.
  Future<void> _openSettingsDialog() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Camera is blocked'),
        content: const Text(
          'You chose "Don\'t ask again", so Android will not show the '
          'request any more. Allow the camera for Bean & Brew in Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const ValueKey('openSettingsButton'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    if (go == true) await widget.photoService.openSettings();
  }

  // --------------------------------------------------------------- location

  Future<void> _locate() async {
    if (_locating || !mounted) return;
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final fix = await widget.locationService.fetch();
      if (mounted) setState(() => _fix = fix);
    } on LocationException catch (e) {
      if (mounted) setState(() => _locationError = e.reason);
    } catch (_) {
      if (mounted) setState(() => _locationError = LocationFailure.other);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  static String _failureText(LocationFailure failure) => switch (failure) {
        LocationFailure.serviceDisabled =>
          'Location is off. Turn on GPS to tag the photo.',
        LocationFailure.denied => 'Location permission denied.',
        LocationFailure.deniedForever => kIsWeb
            ? 'Location is blocked in the browser. Allow it for this site.'
            : 'Location is blocked for Bean & Brew. Allow it in Settings.',
        LocationFailure.timeout => 'No GPS fix in time. Try again outside.',
        LocationFailure.other => 'Could not get the location.',
      };

  // ------------------------------------------------------------------- save

  void _save() {
    final path = _photoPath;
    if (path == null) return;
    final caption = _caption.text.trim();
    final now = DateTime.now();
    context.read<JournalProvider>().add(
          JournalEntry(
            id: '${now.microsecondsSinceEpoch}',
            imagePath: path,
            caption: caption.isEmpty ? defaultCaption : caption,
            latitude: _fix?.latitude,
            longitude: _fix?.longitude,
            accuracy: _fix?.accuracy,
            createdAt: now,
          ),
        );
    _saved = true;
    showSnack(context, 'Saved to your journal');
    Navigator.of(context).pop();
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final photo = _photoPath;

    return Scaffold(
      appBar: AppBar(title: const Text('New entry')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                // ----- preview -----
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Container(
                    key: const ValueKey('photoPreview'),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(18),
                      border:
                          Border.all(color: scheme.outlineVariant, width: 1.5),
                    ),
                    child: _picking
                        ? const Center(child: CircularProgressIndicator())
                        : photo == null
                            ? _placeholder(scheme, textTheme)
                            : Stack(
                                fit: StackFit.expand,
                                children: [
                                  JournalPhoto(path: photo),
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: IconButton.filledTonal(
                                      key: const ValueKey('removePhoto'),
                                      tooltip: 'Remove photo',
                                      onPressed: _removePhoto,
                                      icon: const Icon(Icons.close),
                                    ),
                                  ),
                                ],
                              ),
                  ),
                ),
                const SizedBox(height: 12),

                // ----- camera / gallery -----
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('takePhotoButton'),
                        onPressed:
                            _picking ? null : () => _pick(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera),
                        label: const Text('Camera'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('pickGalleryButton'),
                        onPressed:
                            _picking ? null : () => _pick(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library),
                        label: const Text('Gallery'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // ----- caption -----
                TextField(
                  key: const ValueKey('captionField'),
                  controller: _caption,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Caption',
                    hintText: 'Flat white at the window',
                    prefixIcon: Icon(Icons.edit_note),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 6),

                // ----- location -----
                _locationCard(scheme, textTheme),
                const SizedBox(height: 22),

                // ----- save -----
                FilledButton.icon(
                  key: const ValueKey('saveEntryButton'),
                  onPressed: photo == null ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label:
                      Text(photo == null ? 'Add a photo first' : 'Save entry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder(ColorScheme scheme, TextTheme textTheme) => Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_photo_alternate_outlined,
                  size: 52, color: scheme.primary),
              const SizedBox(height: 8),
              Text('No photo yet', style: textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(
                'Saved at 80% quality, max 1600 px',
                style: textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );

  Widget _locationCard(ColorScheme scheme, TextTheme textTheme) {
    final muted = scheme.onSurfaceVariant;
    final Widget body;
    final fix = _fix;
    final error = _locationError;
    if (_locating) {
      body = const Row(
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          SizedBox(width: 14),
          Expanded(child: Text('Getting a GPS fix (high accuracy)…')),
        ],
      );
    } else if (fix != null) {
      body = Row(
        children: [
          Icon(Icons.my_location, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${fix.latitude.toStringAsFixed(5)}, '
                  '${fix.longitude.toStringAsFixed(5)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Accuracy ±${fix.accuracy.round()} m',
                  style: textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('refreshLocation'),
            tooltip: 'Refresh location',
            onPressed: _locate,
            icon: const Icon(Icons.refresh),
          ),
        ],
      );
    } else {
      final needsSettings = !kIsWeb &&
          (error == LocationFailure.serviceDisabled ||
              error == LocationFailure.deniedForever);
      body = Row(
        children: [
          Icon(Icons.location_off_outlined, color: muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              error == null ? 'No location yet' : _failureText(error),
              style: TextStyle(color: muted),
            ),
          ),
          if (needsSettings)
            TextButton(
              key: const ValueKey('locationSettings'),
              onPressed: error == LocationFailure.serviceDisabled
                  ? widget.locationService.openLocationSettings
                  : widget.locationService.openAppSettings,
              child: const Text('Settings'),
            )
          else
            TextButton(
              key: const ValueKey('retryLocation'),
              onPressed: _locate,
              child: const Text('Try again'),
            ),
        ],
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerHighest,
      child: Padding(padding: const EdgeInsets.all(14), child: body),
    );
  }
}
