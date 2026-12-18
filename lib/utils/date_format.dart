/// "2026-12-12 14:05" (local time), without the intl package.
///
/// One function for the whole app: notes, the photo journal and the order
/// history all show dates the same way.
String formatDateTime(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} '
      '${two(d.hour)}:${two(d.minute)}';
}
