import 'package:flutter/material.dart';

/// Search field, category chips and the "N of M items" line.
///
/// Styled like the menu header of modern coffee apps: a soft pill-shaped
/// search field and one row of pill chips (the selected one is filled).
class CatalogHeader extends StatelessWidget {
  final TextEditingController controller;
  final String category;
  final bool onlyFavorites;
  final List<String> categories;
  final int shown;
  final int total;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearQuery;
  final ValueChanged<String> onCategory;
  final ValueChanged<bool> onFavorites;
  final String hint;

  const CatalogHeader({
    super.key,
    required this.controller,
    required this.category,
    required this.onlyFavorites,
    required this.categories,
    required this.shown,
    required this.total,
    required this.onQueryChanged,
    required this.onClearQuery,
    required this.onCategory,
    required this.onFavorites,
    this.hint = 'Search drinks and desserts',
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The clear button follows the text, even before the debounce fires.
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => TextField(
              controller: controller,
              onChanged: onQueryChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: hint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: onClearQuery,
                      ),
                fillColor: scheme.surfaceContainerHigh,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide(color: scheme.primary, width: 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                FilterChip(
                  avatar: Icon(
                    onlyFavorites ? Icons.favorite : Icons.favorite_border,
                    size: 18,
                    color: onlyFavorites
                        ? scheme.onPrimary
                        : const Color(0xFFE91E63),
                  ),
                  showCheckmark: false,
                  label: const Text('Favorites'),
                  selected: onlyFavorites,
                  onSelected: onFavorites,
                ),
                for (final c in categories)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(c),
                      showCheckmark: false,
                      selected: category == c,
                      onSelected: (_) => onCategory(c),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '$shown of $total items',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}
