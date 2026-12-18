import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/journal_entry.dart';
import '../services/local_storage.dart';

/// A removed entry with its old index (for UNDO).
class RemovedEntry {
  final JournalEntry entry;
  final int index;

  const RemovedEntry(this.entry, this.index);
}

/// The photo diary (LAB 13), saved as a JSON string after every change
/// (same approach as NotesProvider).
class JournalProvider extends ChangeNotifier {
  final SharedPreferences _prefs;
  // NOT final: every change builds a NEW list and assigns it here.
  // Listeners (context.select, Equatable) compare the old and the new
  // reference; a list mutated in place is the same object and looks unchanged.
  List<JournalEntry> _entries = [];

  JournalProvider(this._prefs) {
    _load();
  }

  UnmodifiableListView<JournalEntry> get entries =>
      UnmodifiableListView(_entries);

  void _load() {
    final raw = _prefs.getString(LocalStorage.journalEntries);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _entries = [
          ...decoded
              .whereType<Map<String, dynamic>>()
              .map(JournalEntry.fromJson),
        ];
      }
    } catch (_) {
      _entries = []; // corrupt JSON: start with an empty diary, no crash
    }
  }

  Future<void> _save() => _prefs.setString(
        LocalStorage.journalEntries,
        jsonEncode(_entries.map((e) => e.toJson()).toList()),
      );

  /// Prepends the entry (newest first) and saves.
  void add(JournalEntry entry) {
    _entries = [entry, ..._entries]; // a NEW list, never insert()
    notifyListeners();
    _save();
  }

  /// Removes the entry and saves right away. Returns it for UNDO (or null).
  RemovedEntry? remove(String id) {
    final i = _entries.indexWhere((e) => e.id == id);
    if (i == -1) return null;
    final removed = RemovedEntry(_entries[i], i);
    _entries = [
      for (final e in _entries)
        if (e.id != id) e,
    ];
    notifyListeners();
    _save();
    return removed;
  }

  /// Removes every entry and saves. Returns the old list for UNDO.
  List<JournalEntry> clear() {
    final old = _entries;
    if (old.isEmpty) return const [];
    _entries = [];
    notifyListeners();
    _save();
    return old;
  }

  /// UNDO for [clear]: the old entries come back after any entry saved in
  /// the meantime (newest first stays true), without duplicates.
  void restoreAll(List<JournalEntry> old) {
    final ids = {for (final e in _entries) e.id};
    final missing = [
      for (final e in old)
        if (!ids.contains(e.id)) e,
    ];
    if (missing.isEmpty) return;
    _entries = [..._entries, ...missing];
    notifyListeners();
    _save();
  }

  /// UNDO for [remove]: puts the entry back at its old index.
  void restore(JournalEntry entry, int index) {
    if (_entries.any((e) => e.id == entry.id)) return;
    final at = index > _entries.length ? _entries.length : index;
    _entries = [..._entries.take(at), entry, ..._entries.skip(at)];
    notifyListeners();
    _save();
  }
}
