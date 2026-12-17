import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/models/journal_entry.dart';
import 'package:coffee_house/providers/favorites_provider.dart';
import 'package:coffee_house/providers/journal_provider.dart';
import 'package:coffee_house/providers/notes_provider.dart';

import 'test_helpers.dart';

/// A later change must never alter a list / set that was handed out before:
/// every change creates a NEW collection (the old reference stays as it was).
void main() {
  test('NotesProvider: add / toggle / remove do not change an old snapshot',
      () async {
    final notes = NotesProvider(await mockPrefs());
    notes.add('first');
    final before = notes.notes; // snapshot of the current list
    expect(before.length, 1);
    expect(before.first.isCompleted, isFalse);

    notes.add('second');
    expect(before.length, 1, reason: 'add must not touch the old list');
    expect(notes.notes.length, 2);

    final id = notes.notes.last.id; // "first"
    final afterAdd = notes.notes;
    notes.toggle(id);
    expect(afterAdd.last.isCompleted, isFalse,
        reason: 'toggle must not replace an item inside the old list');
    expect(notes.notes.last.isCompleted, isTrue);

    final afterToggle = notes.notes;
    final removed = notes.remove(id);
    expect(afterToggle.length, 2, reason: 'remove must not touch the old list');
    expect(notes.notes.length, 1);

    final afterRemove = notes.notes;
    notes.restore(removed!.note, removed.index);
    expect(afterRemove.length, 1);
    expect(notes.notes.length, 2);
  });

  test('JournalProvider: add / remove / restore keep old snapshots', () async {
    final journal = JournalProvider(await mockPrefs());
    JournalEntry entry(String id) => JournalEntry(
          id: id,
          imagePath: '/p/$id.jpg',
          caption: id,
          createdAt: DateTime(2026, 12, 12),
        );

    journal.add(entry('a'));
    final before = journal.entries;
    journal.add(entry('b'));
    expect(before.length, 1);
    expect(journal.entries.length, 2);

    final two = journal.entries;
    final removed = journal.remove('a');
    expect(two.length, 2);
    expect(journal.entries.length, 1);

    final one = journal.entries;
    journal.restore(removed!.entry, removed.index);
    expect(one.length, 1);
    expect(journal.entries.length, 2);
  });

  test('FavoritesProvider: toggle does not change an old snapshot', () {
    final favorites = FavoritesProvider();
    favorites.toggle(1);
    final before = favorites.ids;
    expect(before, {1});

    favorites.toggle(2);
    expect(before, {1}, reason: 'adding must not touch the old set');
    expect(favorites.ids, {1, 2});

    final two = favorites.ids;
    favorites.toggle(1);
    expect(two, {1, 2}, reason: 'removing must not touch the old set');
    expect(favorites.ids, {2});
  });
}
