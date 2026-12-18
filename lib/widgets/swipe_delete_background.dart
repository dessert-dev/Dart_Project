import 'package:flutter/material.dart';

import 'swipe_action_background.dart';

/// Red "Delete" strip, revealed while a row is swiped right-to-left.
/// Used where swiping really deletes something (cart line, journal entry,
/// order, note), always with UNDO.
class SwipeDeleteBackground extends StatelessWidget {
  final BorderRadius? borderRadius;

  const SwipeDeleteBackground({super.key, this.borderRadius});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SwipeActionBackground(
      icon: Icons.delete_outline,
      label: 'Delete',
      color: scheme.error,
      foreground: scheme.onError,
      startToEnd: false,
      borderRadius: borderRadius,
    );
  }
}
