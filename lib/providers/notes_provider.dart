import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/note_item.dart';
import '../services/local_storage.dart';

/// A removed note with its old index (for UNDO).
class RemovedNote {
  final NoteItem note;
  final int index;

  const RemovedNote(this.note, this.index);
}

/// The notes of the user, saved to disk as a JSON string after every change.
class NotesProvider extends ChangeNotifier {
  final SharedPreferences _prefs;
  // NOT final: every change builds a NEW list and assigns it here.
  // Listeners (context.select, Equatable) compare the old and the new
  // reference; a list mutated in place is the same object and looks unchanged.
  List<NoteItem> _notes = [];

  NotesProvider(this._prefs) {
    _load();
  }

  UnmodifiableListView<NoteItem> get notes => UnmodifiableListView(_notes);
  int get doneCount => _notes.where((n) => n.isCompleted).length;

  void _load() {
    final raw = _prefs.getString(LocalStorage.notes);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _notes = [
          ...decoded.whereType<Map<String, dynamic>>().map(NoteItem.fromJson),
        ];
      }
    } catch (_) {
      _notes = []; // corrupt JSON: start with an empty list, no crash
    }
  }

  Future<void> _save() => _prefs.setString(
        LocalStorage.notes,
        jsonEncode(_notes.map((n) => n.toJson()).toList()),
      );

  /// "2026-12-01 14:30", without extra packages.
  static String formatDate(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  /// Prepends a new note (newest first) and saves. Empty titles are ignored.
  void add(String title) {
    final text = title.trim();
    if (text.isEmpty) return;
    final now = DateTime.now();
    var id = now.microsecondsSinceEpoch;
    while (_notes.any((n) => n.id == '$id')) {
      id++;
    }
    final note = NoteItem(id: '$id', title: text, dateText: formatDate(now));
    _notes = [note, ..._notes]; // a NEW list, never insert() into the old one
    notifyListeners();
    _save();
  }

  void toggle(String id) {
    final i = _notes.indexWhere((n) => n.id == id);
    if (i == -1) return;
    _notes = [
      for (final n in _notes)
        if (n.id == id) n.copyWith(isCompleted: !n.isCompleted) else n,
    ];
    notifyListeners();
    _save();
  }

  /// Removes the note and saves right away. Returns it for UNDO (or null).
  RemovedNote? remove(String id) {
    final i = _notes.indexWhere((n) => n.id == id);
    if (i == -1) return null;
    final removed = RemovedNote(_notes[i], i);
    _notes = [
      for (final n in _notes)
        if (n.id != id) n,
    ];
    notifyListeners();
    _save();
    return removed;
  }

  /// UNDO for [remove]: puts the note back at its old index.
  void restore(NoteItem note, int index) {
    if (_notes.any((n) => n.id == note.id)) return;
    final at = index > _notes.length ? _notes.length : index;
    _notes = [..._notes.take(at), note, ..._notes.skip(at)];
    notifyListeners();
    _save();
  }
}
