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
              padding: const EdgeInsets.all(16),
              children: [
                // ----- header -----
                Card(
                  margin: EdgeInsets.zero,
                  color: scheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: scheme.primary,
                          child: Icon(Icons.person, color: scheme.onPrimary),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            'Hello, ${settings.displayName}',
                            style: textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ----- account (LAB 12) -----
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: scheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Icon(Icons.account_circle_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Account', style: textTheme.labelMedium),
                              Text(
                                email,
                                key: const ValueKey('accountEmail'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          key: const ValueKey('logoutButton'),
                          onPressed: _logout,
                          icon: const Icon(Icons.logout),
                          label: const Text('Log out'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ----- username -----
                TextField(
                  controller: _nameController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveName(),
                  decoration: const InputDecoration(
                    labelText: 'Username',
                    prefixIcon: Icon(Icons.badge_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _saveName,
                    child: const Text('Save'),
                  ),
                ),

                // ----- dark mode -----
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Dark mode'),
                  secondary: const Icon(Icons.dark_mode_outlined),
                  value: settings.isDarkMode,
                  onChanged: (v) =>
                      context.read<SettingsProvider>().setDarkMode(v),
                ),
                // ----- photo journal (LAB 13) -----
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: scheme.surfaceContainerHighest,
                  child: ListTile(
                    key: const ValueKey('journalTile'),
                    leading: const Icon(Icons.photo_camera_outlined),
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
                ),
                const SizedBox(height: 8),
                // ----- order history -----
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  color: scheme.surfaceContainerHighest,
                  child: ListTile(
                    key: const ValueKey('ordersTile'),
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: const Text('Order history'),
                    subtitle: Text(
                      orderCount == 0
                          ? 'No orders yet'
                          : '$orderCount ${orderCount == 1 ? 'order' : 'orders'}'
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
                ),
                const Divider(),

                // ----- notes -----
                Text(
                  'Notes',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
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
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Add note',
                      onPressed: _addNote,
                      icon: const Icon(Icons.add),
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
                if (count == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No notes yet',
                        style: textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else
                  for (final note in notes.notes)
                    ListTile(
                      key: ValueKey(note.id),
                      contentPadding: EdgeInsets.zero,
                      leading: Checkbox(
                        value: note.isCompleted,
                        onChanged: (_) =>
                            context.read<NotesProvider>().toggle(note.id),
                      ),
                      title: Text(
                        note.title,
                        style: TextStyle(
                          decoration: note.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                          color:
                              note.isCompleted ? scheme.onSurfaceVariant : null,
                        ),
                      ),
                      subtitle: Text(note.dateText),
                      trailing: IconButton(
                        tooltip: 'Delete note',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _deleteNote(note),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
