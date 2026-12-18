/// Keys of the values stored with `shared_preferences` (LAB 11).
///
/// One place for all keys, so a typo cannot silently create a second value.
class LocalStorage {
  LocalStorage._();

  static const String darkMode = 'app_theme_dark_mode'; // bool
  static const String displayName = 'user_display_name'; // String
  static const String notes = 'notes_list'; // String (JSON list)
  static const String cartItems = 'cart_items'; // String (JSON list)
  static const String favoriteIds = 'favorite_ids'; // List<String>

  /// LAB 13: the photo journal (JSON list of JournalEntry).
  static const String journalEntries = 'journal_entries'; // String (JSON list)

  /// The order history (JSON list of Order), newest first.
  static const String orders = 'order_history'; // String (JSON list)

  /// OLD plain-text key of the LAB 12 session. It is no longer written:
  /// the session now lives in encrypted storage (see SessionStorage).
  /// Kept only so `main()` can delete a leftover value.
  static const String authEmail = 'auth_email'; // String

  /// Shown in the header when no name was saved.
  static const String guestName = 'Guest User';
}
