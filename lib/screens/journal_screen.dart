import 'package:flutter/material.dart';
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
import 'new_entry_screen.dart';
import 'photo_viewer_screen.dart';

/// LAB 13: the photo journal feed. Big photo cards with caption, coordinates
/// and time; "New entry" opens [NewEntryScreen] (camera / gallery + GPS).
/// Delete with a swipe left or the trash button, always with UNDO.
class JournalScreen extends StatelessWidget {
  /// Injectable for tests (fakes); the real plugins by default.
  final LocationService locationService;
  final PhotoService photoService;

  const JournalScreen({
    super.key,
    this.locationService = const LocationService(),
    this.photoService = const PhotoService(),
  });

  void _newEntry(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => NewEntryScreen(
            locationService: locationService,
            photoService: photoService,
          ),
        ),
      );

  /// Removes the entry with UNDO. The photo file is deleted only when the
  /// SnackBar closes without UNDO, so UNDO gets the photo back too.
  void _delete(BuildContext context, JournalEntry entry) {
    final journal = context.read<JournalProvider>();
    final removed = journal.remove(entry.id);
    if (removed == null) return;
    showSnack(
      context,
      'Entry deleted',
      actionLabel: 'UNDO',
      onAction: () => journal.restore(removed.entry, removed.index),
    ).closed.then((_) {
      final restored = journal.entries.any((e) => e.id == entry.id);
      if (!restored) photoService.delete(entry.imagePath);
    });
  }

  /// Asks first (Cancel / Clear); UNDO brings the entries back. The photo
  /// files are deleted only when UNDO is no longer possible.
  Future<void> _clearAll(BuildContext context) async {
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
    if (!ok || !context.mounted) return;
    final old = journal.clear();
    showSnack(
      context,
      'Photo journal cleared',
      actionLabel: 'UNDO',
      onAction: () => journal.restoreAll(old),
    ).closed.then((_) {
      final back = {for (final e in journal.entries) e.id};
      for (final e in old) {
        if (!back.contains(e.id)) photoService.delete(e.imagePath);
      }
    });
  }

  /// Full screen; its trash button closes it with true = delete the entry.
  Future<void> _openPhoto(BuildContext context, JournalEntry entry) async {
    final delete = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => PhotoViewerScreen(entry: entry),
      ),
    );
    if (delete == true && context.mounted) _delete(context, entry);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final entries = context.watch<JournalProvider>().entries;

    return Scaffold(
      appBar: AppBar(title: const Text('Photo Journal')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('newEntryButton'),
        onPressed: () => _newEntry(context),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('New entry'),
      ),
      body: SafeArea(
        child: entries.isEmpty
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.photo_camera_back_outlined,
                          size: 64, color: scheme.primary),
                      const SizedBox(height: 12),
                      Text(
                        'No entries yet',
                        style: textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Take a photo of your coffee. The app adds the GPS '
                        'point and keeps everything on the phone.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      SectionHeader(
                        'Diary',
                        onClearAll: () => _clearAll(context),
                      ),
                      for (final entry in entries) ...[
                        Dismissible(
                          key: ValueKey(entry.id),
                          direction: DismissDirection.endToStart,
                          background: SwipeDeleteBackground(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onDismissed: (_) => _delete(context, entry),
                          child: _JournalCard(
                            entry: entry,
                            onOpen: () => _openPhoto(context, entry),
                            onDelete: () => _delete(context, entry),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      Text(
                        'Tap a photo to open it. Swipe left or tap the trash '
                        'can to delete it.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _JournalCard extends StatelessWidget {
  final JournalEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  const _JournalCard({
    required this.entry,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final muted = scheme.onSurfaceVariant;
    // Decode a copy about as wide as the card, not the full photo.
    final cacheWidth = (MediaQuery.sizeOf(context).width.clamp(0, 720) *
            MediaQuery.devicePixelRatioOf(context))
        .round();

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('openEntry_${entry.id}'),
            onTap: onOpen,
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Hero(
                tag: PhotoViewerScreen.heroTag(entry),
                child: JournalPhoto(
                  path: entry.imagePath,
                  cacheWidth: cacheWidth,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.caption,
                        style: textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            entry.hasLocation
                                ? Icons.place
                                : Icons.location_off_outlined,
                            size: 16,
                            color: entry.hasLocation ? scheme.primary : muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              PhotoViewerScreen.coordsText(entry),
                              style:
                                  textTheme.bodySmall?.copyWith(color: muted),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.schedule, size: 16, color: muted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              formatDateTime(entry.createdAt),
                              style:
                                  textTheme.bodySmall?.copyWith(color: muted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey('deleteEntry_${entry.id}'),
                  tooltip: 'Delete entry',
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline, color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
