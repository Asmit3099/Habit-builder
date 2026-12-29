import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../data/app_state.dart';
import '../../logic/app_lock.dart';
import '../../models/models.dart';
import '../../services/native_bridge.dart';
import '../../ui/common.dart';
import '../../ui/locked_apps.dart';
import '../../ui/settings_ui.dart';
import '../../utils/dates.dart';
import 'app_lock_edit_screen.dart';

/// All app locks: which apps, what opens them, and an on/off switch.
class AppLocksScreen extends StatefulWidget {
  const AppLocksScreen({super.key});

  @override
  State<AppLocksScreen> createState() => _AppLocksScreenState();
}

class _AppLocksScreenState extends State<AppLocksScreen> {
  LockPermissions? _allowed;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
    LockedApps.load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final p = await NativeBridge.lockPermissions();
    if (mounted) setState(() => _allowed = p);
  }

  Future<void> _edit(AppLock? lock) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => AppLockEditScreen(lock: lock)));
    await _check();
  }

  Future<void> _permissions() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const LockPermissionsScreen()));
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final locks = state.appLocks;
    final scheme = Theme.of(context).colorScheme;
    final add = FilledButton.icon(
      onPressed: () => _edit(null),
      icon: const Icon(Icons.add),
      label: const Text('Lock apps'),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('App locks')),
      floatingActionButton: locks.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(null),
              icon: const Icon(Icons.add),
              label: const Text('Lock apps'),
            ),
      body: locks.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: Icons.lock_outline_rounded,
                  title: 'First the habit, then the app',
                  message: 'Pick apps that stay closed until a habit or to-do is done. '
                      'Tick it off, and they open for the rest of the day.',
                  actions: [add],
                ),
              ),
            )
          : ListView(
              padding: settingsPadding(context) + const EdgeInsets.only(bottom: 72),
              children: [
                if (_allowed != null && !_allowed!.canLock)
                  Card(
                    margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    color: scheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Android does not let ${AppConfig.appName} lock apps yet, so nothing is locked.',
                            style: TextStyle(color: scheme.onErrorContainer),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(onPressed: _permissions, child: const Text('Turn on')),
                        ],
                      ),
                    ),
                  ),
                ValueListenableBuilder(
                  valueListenable: LockedApps.names,
                  builder: (context, names, _) => SettingsGroup(
                    children: [
                      for (final l in locks)
                        _LockRow(lock: l, names: names, allowed: _allowed?.canLock ?? true, onTap: () => _edit(l)),
                    ],
                  ),
                ),
                const SettingsNote(
                  'Need a locked app for a moment? Its lock page can open it for 5 minutes, three times a day. '
                  'Days off and rest days are free.',
                ),
                if (_allowed?.canLock ?? false)
                  SettingsNote(
                    _allowed!.alarm
                        ? 'If an app opens although it is locked, your phone may have stopped ${AppConfig.appName} to save '
                            'battery. See Settings, Reminders arriving late?'
                        : 'Allow alarms for ${AppConfig.appName}, so that locks also start on time while it is closed.',
                  ),
                if (_allowed != null && _allowed!.canLock && !_allowed!.alarm)
                  Align(
                    child: TextButton(
                      onPressed: () => NativeBridge.openLockSettings('alarm'),
                      child: const Text('Allow alarms'),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _LockRow extends StatelessWidget {
  const _LockRow({required this.lock, required this.names, required this.allowed, required this.onTap});

  final AppLock lock;
  final Map<String, String> names;

  /// Whether Android lets the app lock anything.
  final bool allowed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final where = state.lockStateOf(lock);
    final locked = allowed && where == AppLockState.locked;
    final apps = appNames(lock.packages, names);
    return Semantics(
      container: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [for (final p in lock.packages.take(5)) AppIcon(p, size: 32)],
                    ),
                    const SizedBox(height: 8),
                    Text(apps, style: t.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      targetText(state, lock),
                      style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                          size: 16,
                          color: locked ? t.colorScheme.primary : t.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            where == AppLockState.locked && !allowed ? 'Waiting for permission' : stateText(where, lock),
                            style: t.textTheme.bodyMedium?.copyWith(
                              color: locked ? t.colorScheme.primary : t.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Lock $apps',
                child: Switch(
                  value: lock.enabled,
                  onChanged: (v) => state.saveLock(lock.copy()..enabled = v),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String targetText(AppState state, AppLock l) {
  final name = l.targetType == LinkedType.task ? state.lockTask(l)?.title : state.lockHabit(l)?.name;
  return name == null ? 'Its habit or to-do is gone' : 'Until done: $name';
}

String stateText(AppLockState where, AppLock l) => switch (where) {
      AppLockState.off => 'Off',
      AppLockState.noTarget => 'Choose another habit',
      AppLockState.notToday => 'Nothing to do today, open',
      AppLockState.done => 'Done, open for today',
      AppLockState.finished => 'Done, this lock has ended',
      AppLockState.later => 'Open until ${formatMinutes(l.startTime)}',
      AppLockState.locked => 'Locked now',
    };
