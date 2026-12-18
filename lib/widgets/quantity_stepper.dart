import 'package:flutter/material.dart';

/// Compact "–  2  +" pill (cart lines, product screen).
///
/// With [onRemove] the minus turns into a trash can at quantity 1, like in
/// Wolt / Dodo: one more tap on "–" removes the line instead of doing
/// nothing.
class QuantityStepper extends StatelessWidget {
  final int value;

  /// Null = disabled (for example at the lower limit without [onRemove]).
  final VoidCallback? onMinus;

  /// Null = disabled (the upper limit is reached).
  final VoidCallback? onPlus;

  /// Shown instead of "–" when [value] is 1.
  final VoidCallback? onRemove;

  const QuantityStepper({
    super.key,
    required this.value,
    required this.onMinus,
    required this.onPlus,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final removeMode = onRemove != null && value <= 1;
    return Container(
      decoration: ShapeDecoration(
        color: scheme.surfaceContainerHigh,
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            tooltip: removeMode ? 'Remove' : 'Decrease quantity',
            icon: removeMode ? Icons.delete_outline : Icons.remove,
            onPressed: removeMode ? onRemove : onMinus,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 24),
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          _StepButton(
            tooltip: 'Increase quantity',
            icon: Icons.add,
            onPressed: onPlus,
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  const _StepButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    );
  }
}
