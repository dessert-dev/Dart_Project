import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:coffee_house/models/journal_entry.dart';
import 'package:coffee_house/providers/journal_provider.dart';

import 'test_helpers.dart';

JournalEntry entry(String id, {double? lat}) => JournalEntry(
      id: id,
      imagePath: '/photos/$id.jpg',
      caption: 'cap $id',
      latitude: lat,
      longitude: lat == null ? null : 76.9099,
      accuracy: lat == null ? null : 5,
      createdAt: DateTime(2026, 12, 12, 14, 5),
    );

void main() {
  group('JournalEntry', () {
    test('toJson / fromJson round trip (with and without location)', () {
      for (final e in [entry('a', lat: 43.2369), entry('b')]) {
        final back = JournalEntry.fromJson(
          jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>,
        );
        expect(back, e);
      }
      expect(entry('b').hasLocation, isFalse);
      expect(entry('a', lat: 1).hasLocation, isTrue);
    });

    test('fromJson with missing fields does not throw', () {
      final e = JournalEntry.fromJson(const <String, dynamic>{});
      expect(e.caption, '');
      expect(e.latitude, isNull);
    });
  });

  group('JournalProvider', () {
    test('add prepends, remove + restore keep the order', () async {
      final journal = JournalProvider(await mockPrefs());
      journal.add(entry('1'));
      journal.add(entry('2'));
      journal.add(entry('3'));
      expect(journal.entries.map((e) => e.id), ['3', '2', '1']);

      final removed = journal.remove('2')!;
      expect(removed.index, 1);
      expect(journal.entries.map((e) => e.id), ['3', '1']);
      expect(journal.remove('nope'), isNull);

      journal.restore(removed.entry, removed.index);
      expect(journal.entries.map((e) => e.id), ['3', '2', '1']);
      journal.restore(removed.entry, removed.index); // no duplicates
      expect(journal.entries.length, 3);
    });

    test('clear (saved) and restoreAll: newer entries stay on top', () async {
      final prefs = await mockPrefs();
      final journal = JournalProvider(prefs);
      expect(journal.clear(), isEmpty);
      journal
        ..add(entry('1'))
        ..add(entry('2'));
      final old = journal.clear();
      expect(journal.entries, isEmpty);
      expect(JournalProvider(prefs).entries, isEmpty);

      journal.add(entry('3'));
      journal.restoreAll(old);
      journal.restoreAll(old); // no duplicates
      expect(journal.entries.map((e) => e.id), ['3', '2', '1']);
      expect(JournalProvider(prefs).entries.map((e) => e.id), ['3', '2', '1']);
    });

    test('persists and survives a restart', () async {
      final prefs = await mockPrefs();
      final journal = JournalProvider(prefs);
      journal.add(entry('1', lat: 43.2369));
      journal.add(entry('2'));
      expect(prefs.getString('journal_entries'), contains('cap 1'));

      final again = JournalProvider(prefs);
      expect(again.entries.map((e) => e.id), ['2', '1']);
      expect(again.entries.last, entry('1', lat: 43.2369));

      again.remove('2');
      expect(prefs.getString('journal_entries'), isNot(contains('cap 2')));
    });

    test('corrupt JSON gives an empty list', () async {
      final prefs = await mockPrefs({'journal_entries': '{not json'});
      expect(JournalProvider(prefs).entries, isEmpty);
      final prefs2 = await mockPrefs({'journal_entries': '"text"'});
      expect(JournalProvider(prefs2).entries, isEmpty);
    });
  });
}
