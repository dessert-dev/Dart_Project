import 'package:flutter/material.dart';

import 'confirm_dialog.dart';

/// One "Clear All" for the whole app: cart, notes, photo journal and order
/// history look and work the same way.
///
/// 1. [SectionHeader] puts the section title on the left and the
///    [ClearAllButton] on the right (only when there is something to clear).
/// 2. The button opens [confirmClearAll]: "Cancel" or the red "Clear".
/// 3. After "Clear" the screen shows a SnackBar with UNDO.

/// The soft red "Clear All" pill.
class ClearAllButton extends StatelessWidget {
  final VoidCallback onPressed;

  const ClearAllButton({
    super.key = const ValueKey('clearAllButton'),
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton.tonalIcon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: scheme.errorContainer.withValues(alpha: 0.7),
        foregroundColor: scheme.onErrorContainer,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
      label: const Text('Clear All'),
    );
  }
}

/// "Notes ........ [Clear All]". Without [onClearAll] only the title is
/// shown; the row keeps the same height, so nothing jumps when the last
/// item is removed.
class SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onClearAll;

  const SectionHeader(this.title, {super.key, this.onClearAll});

  @override
  Widget build(BuildContext context) {
    final clear = onClearAll;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ),
            if (clear != null) ClearAllButton(onPressed: clear),
          ],
        ),
      ),
    );
  }
}

/// The question every Clear All asks. True only after the red "Clear".
Future<bool> confirmClearAll(
  BuildContext context, {
  required String title,
  required String message,
  required IconData icon,
  Key? confirmKey,
}) {
  return showConfirmDialog(
    context,
    title: title,
    message: message,
    confirmLabel: 'Clear',
    icon: icon,
    confirmKey: confirmKey,
  );
}

/// "1 note" / "3 notes".
String countLabel(int count, String one, [String? many]) =>
    '$count ${count == 1 ? one : (many ?? '${one}s')}';
