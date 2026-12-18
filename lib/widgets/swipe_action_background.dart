import 'package:flutter/material.dart';

/// What the user sees under a row while swiping it: a coloured strip with an
/// icon AND a word, so the action is clear before the finger is lifted
/// (like Mail / Gmail swipe actions).
///
/// [startToEnd] = the row moves to the right, so the hint sits on the left.
class SwipeActionBackground extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color foreground;
  final bool startToEnd;
  final BorderRadius? borderRadius;

  const SwipeActionBackground({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.foreground = Colors.white,
    required this.startToEnd,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final children = [
      Icon(icon, color: foreground),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: foreground, fontWeight: FontWeight.w700),
        ),
      ),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(color: color, borderRadius: borderRadius),
      child: Row(
        mainAxisAlignment:
            startToEnd ? MainAxisAlignment.start : MainAxisAlignment.end,
        children: startToEnd ? children : children.reversed.toList(),
      ),
    );
  }
}
