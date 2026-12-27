import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../services/backup.dart';
import '../../services/focus_timer.dart';
import '../../ui/common.dart';
import '../../ui/settings_ui.dart';
import '../../utils/dates.dart';

/// "Today", "20 Dec", or null when there is no backup yet.
String? lastBackup(AppState state) {
  final d = DateTime.tryParse(state.meta('lastBackupAt') ?? '');
  return d == null ? null : friendlyDate(dateKey(d));
}

/// Save everything to a file, or replace everything with one (SET-2).
class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final last = lastBackup(state);
    return Scaffold(
      appBar: AppBar(title: const Text('Backup')),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          Card(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    last == null ? 'No backup yet' : 'Last backup: $last',
                    style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Your data lives only on this phone. A backup file holds your habits with their whole '
                    'history, to-dos, chores, focus sessions and settings.',
                    style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Export backup'),
                    onPressed: () async {
                      try {
                        final ok = await BackupService.export(state);
                        if (ok && context.mounted) showSnack(context, 'Backup saved.');
                      } catch (e) {
                        if (context.mounted) showSnack(context, 'Could not save the backup.');
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restore),
                    label: const Text('Import backup'),
                    onPressed: () => _import(context, state),
                  ),
                ],
              ),
            ),
          ),
          const SettingsNote('Importing replaces everything in the app with what is in the file. '
              'To move to a new phone, keep the file somewhere you can open it from there.'),
        ],
      ),
    );
  }

  Future<void> _import(BuildContext context, AppState state) async {
    Map<String, Object?>? data;
    try {
      data = await BackupService.pickBackup();
    } on FormatException catch (e) {
      if (context.mounted) showSnack(context, e.message);
      return;
    } catch (_) {
      if (context.mounted) showSnack(context, 'Could not read that file.');
      return;
    }
    if (data == null || !context.mounted) return;
    final when = DateTime.tryParse('${data['exportedAt']}');
    final ok = await confirm(
      context,
      title: 'Restore this backup?',
      message: 'All current habits, tasks, chores and focus history will be replaced'
          '${when != null ? ' with the backup from ${friendlyDate(dateKey(when))}' : ''}. '
          'This cannot be undone.',
      action: 'Restore',
    );
    if (!ok || !context.mounted) return;
    final timer = context.read<FocusTimerController>();
    try {
      await state.importData(data);
      if (context.mounted) showSnack(context, 'Backup restored.');
      await timer.configure(clearLink: true);
    } on FormatException catch (e) {
      if (context.mounted) showSnack(context, e.message);
    } catch (_) {
      if (context.mounted) showSnack(context, 'That backup could not be restored.');
    }
  }
}
