import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// A picture of the journal. Local file on Android / iOS, a data: url on web
/// (dart:io File cannot be used in the browser). A missing / broken file shows
/// a placeholder instead of throwing.
class JournalPhoto extends StatelessWidget {
  final String path;
  final BoxFit fit;

  /// Decode a smaller copy (about as wide as the card) to save memory.
  final int? cacheWidth;

  const JournalPhoto({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget broken(BuildContext _, Object error, StackTrace? stack) =>
        ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: Center(
            child: Icon(Icons.broken_image_outlined,
                color: scheme.onSurfaceVariant),
          ),
        );
    if (path.startsWith('data:')) {
      // Web photo saved as a data: url (camera or gallery in the browser).
      final data = Uri.tryParse(path)?.data;
      if (data == null) return broken(context, 'bad data url', null);
      return Image.memory(
        data.contentAsBytes(),
        fit: fit,
        cacheWidth: cacheWidth,
        gaplessPlayback: true,
        errorBuilder: broken,
      );
    }
    return kIsWeb
        ? Image.network(path,
            fit: fit, cacheWidth: cacheWidth, errorBuilder: broken)
        : Image.file(File(path),
            fit: fit, cacheWidth: cacheWidth, errorBuilder: broken);
  }
}
