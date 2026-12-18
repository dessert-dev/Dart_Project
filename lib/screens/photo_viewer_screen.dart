import 'package:flutter/material.dart';

import '../models/journal_entry.dart';
import '../utils/date_format.dart';
import '../widgets/journal_photo.dart';

/// Full-screen view of a saved journal photo: pinch / scroll to zoom
/// (InteractiveViewer), double tap resets, Hero animation from the thumbnail.
/// Caption, coordinates and time are shown at the bottom.
///
/// The trash button closes the screen with `true`: the journal then deletes
/// the entry and offers UNDO (the same path as the trash button in the list).
class PhotoViewerScreen extends StatefulWidget {
  final JournalEntry entry;

  const PhotoViewerScreen({super.key, required this.entry});

  /// Hero tag shared with the thumbnail in the diary list.
  static String heroTag(JournalEntry entry) => 'journal_photo_${entry.id}';

  /// "43.236900, 76.909900 · ±5 m" or "No location".
  static String coordsText(JournalEntry e) => e.hasLocation
      ? '${e.latitude!.toStringAsFixed(6)}, ${e.longitude!.toStringAsFixed(6)}'
          '${e.accuracy == null ? '' : ' · ±${e.accuracy!.round()} m'}'
      : 'No location';

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  final _zoom = TransformationController();

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black54,
        foregroundColor: Colors.white,
        // The app theme gives titles a dark color: white on this black bar.
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        title: Text(entry.caption, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            key: const ValueKey('deletePhoto'),
            tooltip: 'Delete entry',
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.delete_outline),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onDoubleTap: () => _zoom.value = Matrix4.identity(),
              child: InteractiveViewer(
                transformationController: _zoom,
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: Hero(
                    tag: PhotoViewerScreen.heroTag(entry),
                    child: JournalPhoto(
                      path: entry.imagePath,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Caption, coordinates and time.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 32, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        entry.caption,
                        style: textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.place_outlined,
                              size: 16, color: Colors.white70),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              PhotoViewerScreen.coordsText(entry),
                              style: textTheme.bodySmall
                                  ?.copyWith(color: Colors.white70),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.schedule,
                              size: 16, color: Colors.white70),
                          const SizedBox(width: 4),
                          Text(
                            formatDateTime(entry.createdAt),
                            style: textTheme.bodySmall
                                ?.copyWith(color: Colors.white70),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
