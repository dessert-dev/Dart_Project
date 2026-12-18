import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';

import '../blocs/auth/auth_cubit.dart';
import '../blocs/auth/auth_state.dart';
import '../models/note_item.dart';
import '../providers/notes_provider.dart';
import '../providers/orders_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/snackbar.dart';
import '../widgets/confirm_dialog.dart';
import 'journal_screen.dart';
import 'login_screen.dart';
import 'order_history_screen.dart';

/// LAB 11 on ONE screen: user name, dark mode and the notes list.
/// Everything here survives a cold restart (shared_preferences).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _nameController;
  final _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: context.read<SettingsProvider>().savedName,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    FocusScope.of(context).unfocus();
    await context.read<SettingsProvider>().saveDisplayName(
          _nameController.text,
        );
    if (!mounted) return;
    showSnack(context, 'Name saved');
  }

  /// Forget the session and go back to the login screen.
  /// The cart and favorites stay: they belong to the device.
  void _logout() {
    context.read<AuthCubit>().logout();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _addNote() {
    final text = _noteController.text.trim();
    if (text.isEmpty) return;
    context.read<NotesProvider>().add(text);
    _noteController.clear();
  }

  void _deleteNote(NoteItem note) {
    final notes = context.read<NotesProvider>();
    final removed = notes.remove(note.id);
    if (removed == null) return;
    showSnack(
      context,
      'Note deleted',
      actionLabel: 'UNDO',
      onAction: () => notes.restore(removed.note, removed.index),
    );
  }

  /// Asks first, then removes every note; UNDO brings them back.
  Future<void> _clearNotes() async {
    final notes = context.read<NotesProvider>();
    final count = notes.notes.length;
    final ok = await showConfirmDialog(
      context,
      title: 'Delete all notes?',
      message: count == 1
          ? 'Your note will be deleted.'
          : 'All $count notes will be deleted.',
      confirmLabel: 'Delete',
      icon: Icons.delete_sweep_outlined,
      confirmKey: const ValueKey('confirmClearNotes'),
    );
    if (!ok || !mounted) return;
    final old = notes.clear();
    showSnack(
      context,
      'Notes deleted',
      actionLabel: 'UNDO',
      onAction: () => notes.restoreAll(old),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final notes = context.watch<NotesProvider>();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final count = notes.notes.length;
    final orderCount = context.watch<OrdersProvider>().orders.length;
    final auth = context.watch<AuthCubit>().state;
    final email = auth is AuthSuccess ? auth.email : '';

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Notes')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // ----- header: who is logged in (LAB 12) -----
                Card(
                  color: scheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: scheme.primary,
                              child: Text(
                                _initial(settings.displayName),
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Hello, ${settings.displayName}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                  if (email.isNotEmpty)
                                    Text(
                                      email,
                                      key: const ValueKey('accountEmail'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: scheme.onPrimaryContainer
                                            .withValues(alpha: 0.75),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            key: const ValueKey('logoutButton'),
                            onPressed: _logout,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: scheme.onPrimaryContainer,
                              side: BorderSide(
                                color: scheme.onPrimaryContainer
                                    .withValues(alpha: 0.4),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.logout, size: 18),
                            label: const Text('Log out'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ----- username -----
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nameController,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _saveName(),
                        decoration: const InputDecoration(
                          labelText: 'Username',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: FilledButton(
                        onPressed: _saveName,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ----- settings: one rounded group, like iOS Settings -----
                const _SectionLabel('Settings'),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text('Dark mode'),
                        secondary: const _TileIcon(Icons.dark_mode_outlined),
                        value: settings.isDarkMode,
                        onChanged: (v) =>
                            context.read<SettingsProvider>().setDarkMode(v),
                      ),
                      const Divider(height: 1, indent: 72),
                      // ----- photo journal (LAB 13) -----
                      ListTile(
                        key: const ValueKey('journalTile'),
                        leading: const _TileIcon(Icons.photo_camera_outlined),
                        title: const Text('Photo Journal'),
                        subtitle: const Text('Coffee photos with location'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const JournalScreen(),
                          ),
                        ),
                      ),
                      const Divider(height: 1, indent: 72),
                      // ----- order history -----
                      ListTile(
                        key: const ValueKey('ordersTile'),
                        leading: const _TileIcon(Icons.receipt_long_outlined),
                        title: const Text('Order history'),
                        subtitle: Text(
                          orderCount == 0
                              ? 'No orders yet'
                              : '$orderCount '
                                  '${orderCount == 1 ? 'order' : 'orders'}'
                                  ' · order again in one tap',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const OrderHistoryScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // ----- notes -----
                Row(
                  children: [
                    const Expanded(child: _SectionLabel('Notes')),
                    if (count > 0)
                      TextButton.icon(
                        onPressed: _clearNotes,
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.error,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                        label: const Text('Clear all'),
                      ),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _noteController,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _addNote(),
                        decoration: const InputDecoration(
                          labelText: 'New note',
                          prefixIcon: Icon(Icons.edit_note),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: IconButton.filled(
                        tooltip: 'Add note',
                        onPressed: _addNote,
                        icon: const Icon(Icons.add),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$count ${count == 1 ? 'note' : 'notes'}'
                  ' · ${notes.doneCount} done',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                if (count == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.sticky_note_2_outlined,
                          size: 40,
                          color: scheme.outline,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No notes yet',
                          style: textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < notes.notes.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 64),
                          _NoteTile(
                            note: notes.notes[i],
                            onToggle: () => context
                                .read<NotesProvider>()
                                .toggle(notes.notes[i].id),
                            onDelete: () => _deleteNote(notes.notes[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// First letter of the name for the avatar ("G" for Guest User).
  static String _initial(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase();
  }
}

/// Small grey caption above a group ("Settings", "Notes").
class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

/// Icon in a soft rounded square, like the rows of iOS / Android settings.
class _TileIcon extends StatelessWidget {
  final IconData icon;

  const _TileIcon(this.icon);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: scheme.onPrimaryContainer, size: 22),
    );
  }
}

class _NoteTile extends StatelessWidget {
  final NoteItem note;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _NoteTile({
    required this.note,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey(note.id),
      contentPadding: const EdgeInsets.only(left: 8, right: 4),
      leading: Checkbox(
        value: note.isCompleted,
        onChanged: (_) => onToggle(),
      ),
      title: Text(
        note.title,
        style: TextStyle(
          decoration: note.isCompleted ? TextDecoration.lineThrough : null,
          color: note.isCompleted ? scheme.onSurfaceVariant : null,
        ),
      ),
      subtitle: Text(note.dateText),
      trailing: IconButton(
        tooltip: 'Delete note',
        icon: const Icon(Icons.delete_outline),
        onPressed: onDelete,
      ),
    );
  }
}
