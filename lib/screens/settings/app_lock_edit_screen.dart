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

/// Makes or changes one lock: which apps, until what is done, and from when.
class AppLockEditScreen extends StatefulWidget {
  const AppLockEditScreen({super.key, this.lock});

  final AppLock? lock;

  @override
  State<AppLockEditScreen> createState() => _AppLockEditScreenState();
}

class _AppLockEditScreenState extends State<AppLockEditScreen> {
  late List<String> _apps = [...?widget.lock?.packages];
  late LinkedType _type = widget.lock?.targetType ?? LinkedType.none;
  late int? _id = widget.lock?.targetId;
  late int _start = widget.lock?.startTime ?? 0;

  @override
  void initState() {
    super.initState();
    LockedApps.load();
  }

  Future<void> _pickApps() async {
    final apps = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => AppPickerScreen(selected: _apps)),
    );
    if (apps != null && mounted) setState(() => _apps = apps);
  }

  Future<void> _pickTarget(AppState state) async {
    final habits = state.activeHabits.where(canUnlock).toList();
    final tasks = [...state.overdueTasks, ...state.todayOpenTasks, ...state.upcomingTasks];
    final picked = await showSettingsSheet<(LinkedType, int)>(
      context,
      title: 'Until what is done?',
      builder: (ctx) {
        Widget row(LinkedType type, int id, Widget icon, String name, [String? note]) {
          final on = _type == type && _id == id;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: icon,
            title: Text(name),
            subtitle: note == null ? null : Text(note),
            selected: on,
            trailing: on ? const Icon(Icons.check_rounded) : null,
            onTap: () => Navigator.pop(ctx, (type, id)),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (habits.isEmpty && tasks.isEmpty) const SettingsNote('Add a habit or a to-do first, then come back here.'),
            if (habits.isNotEmpty) const SectionHeader('Habits · every day they are due'),
            for (final h in habits)
              row(LinkedType.habit, h.id!, Icon(habitIcon(h.icon), color: habitColor(ctx, h.color)), h.name),
            if (tasks.isNotEmpty) const SectionHeader('To-dos · once'),
            for (final t in tasks)
              row(LinkedType.task, t.id!, const Icon(Icons.task_alt), t.title,
                  t.dueDate == null ? null : friendlyDate(t.dueDate!)),
            if (state.activeHabits.any((h) => h.type == HabitType.quit))
              const SettingsNote('Habits to quit are not here: they are only finished when the day is over.'),
          ],
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      _type = picked.$1;
      _id = picked.$2;
    });
  }

  Future<void> _pickStart() async {
    final allDay = await showChoices(
      context,
      title: 'Lock from',
      options: const [(true, 'The start of the day'), (false, 'A time you choose')],
      selected: _start == 0,
    );
    if (allDay == null || !mounted) return;
    final time = allDay ? 0 : await pickTime(context, _start == 0 ? 7 * 60 : _start);
    if (time != null && mounted) setState(() => _start = time);
  }

  Future<void> _save(AppState state) async {
    final navigator = Navigator.of(context);
    await state.saveLock(AppLock(
      id: widget.lock?.id,
      targetType: _type,
      targetId: _id!,
      packages: _apps,
      startTime: _start,
      enabled: widget.lock?.enabled ?? true,
    ));
    final allowed = await NativeBridge.lockPermissions();
    if (!mounted) return;
    if (allowed == null || allowed.canLock) {
      navigator.pop();
    } else {
      navigator.pushReplacement(MaterialPageRoute(builder: (_) => const LockPermissionsScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final habit = _type == LinkedType.habit ? state.habitById(_id) : null;
    final task = _type == LinkedType.task ? state.taskById(_id) : null;
    final ready = _apps.isNotEmpty && (habit != null || task != null);
    final lock = widget.lock;

    return Scaffold(
      appBar: AppBar(
        title: Text(lock == null ? 'New app lock' : 'App lock'),
        actions: [
          if (lock != null)
            IconButton(
              tooltip: 'Delete this lock',
              icon: const Icon(Icons.delete_outline),
              onPressed: () {
                state.deleteLock(lock);
                showSnack(context, 'Lock deleted', undo: () => state.saveLock(lock));
                Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          ValueListenableBuilder(
            valueListenable: LockedApps.names,
            builder: (context, names, _) => SettingsGroup(
              children: [
                SettingRow(
                  icon: Icons.apps_rounded,
                  label: 'Lock these apps',
                  value: _apps.isEmpty ? 'Choose' : appNames(_apps, names),
                  onTap: _pickApps,
                ),
                SettingRow(
                  icon: habit != null ? habitIcon(habit.icon) : Icons.task_alt,
                  color: habit == null ? null : habitColor(context, habit.color),
                  label: 'Until this is done',
                  value: habit?.name ?? task?.title ?? 'Choose',
                  onTap: () => _pickTarget(state),
                ),
                SettingRow(
                  icon: Icons.schedule,
                  label: 'Lock from',
                  value: _start == 0 ? 'Start of the day' : formatMinutes(_start),
                  onTap: _pickStart,
                ),
              ],
            ),
          ),
          SettingsNote(
            task != null
                ? 'The apps stay closed until you tick this to-do. After that the lock has ended.'
                : habit?.type == HabitType.measure || (habit?.timesPerDay ?? 1) > 1
                    ? "The apps open when you reach the goal, and lock again on the habit's next day."
                    : "The apps open when you tick the habit, and lock again on its next day. Days off are free.",
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: FilledButton(
              onPressed: ready ? () => _save(state) : null,
              child: Text(lock == null ? 'Turn on the lock' : 'Save'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Every app that can be locked, with a search field.
class AppPickerScreen extends StatefulWidget {
  const AppPickerScreen({super.key, required this.selected});

  final List<String> selected;

  @override
  State<AppPickerScreen> createState() => _AppPickerScreenState();
}

class _AppPickerScreenState extends State<AppPickerScreen> {
  late final Set<String> _on = {...widget.selected};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lock these apps')),
      body: ValueListenableBuilder(
        valueListenable: LockedApps.names,
        builder: (context, names, _) {
          if (names.isEmpty) {
            return Center(
              child: LockedApps.loaded
                  ? const SettingsNote('Android did not list any apps. Go back and try again.')
                  : const CircularProgressIndicator(),
            );
          }
          final q = _query.trim().toLowerCase();
          final found = names.entries.where((e) => e.value.toLowerCase().contains(q)).toList();
          // Chosen before this page opened: on top, and they stay there while tapping.
          bool first(MapEntry<String, String> e) => widget.selected.contains(e.key);
          final apps = [...found.where(first), ...found.where((e) => !first(e))];
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(hintText: 'Search apps', prefixIcon: Icon(Icons.search)),
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              Expanded(
                child: apps.isEmpty
                    ? const SettingsNote('No app with that name.')
                    : ListView.builder(
                        itemCount: apps.length,
                        itemBuilder: (_, i) {
                          final MapEntry(key: package, value: name) = apps[i];
                          return CheckboxListTile(
                            key: ValueKey(package),
                            secondary: AppIcon(package),
                            title: Text(name),
                            value: _on.contains(package),
                            onChanged: (v) => setState(() => v! ? _on.add(package) : _on.remove(package)),
                          );
                        },
                      ),
              ),
              const SettingsNote(
                'Settings, the phone app, your home screen, Google Play and ${AppConfig.appName} can always be opened.',
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      // Keeps apps that are not on this phone, such as from a backup.
                      onPressed: () => Navigator.pop(context, _on.toList()..sort()),
                      child: Text(switch (_on.length) { 0 => 'Done', 1 => 'Lock 1 app', final n => 'Lock $n apps' }),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The switches Android wants for app locks, each explained before its page opens.
class LockPermissionsScreen extends StatefulWidget {
  const LockPermissionsScreen({super.key});

  @override
  State<LockPermissionsScreen> createState() => _LockPermissionsScreenState();
}

class _LockPermissionsScreenState extends State<LockPermissionsScreen> {
  LockPermissions? _allowed;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    _check();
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

  Future<void> _open(String permission) async {
    final ok = await NativeBridge.openLockSettings(permission);
    if (!ok && mounted) showSnack(context, "Could not open Android's settings.");
  }

  @override
  Widget build(BuildContext context) {
    final a = _allowed;
    final canLock = a?.canLock ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Let locks work')),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          const SettingsNote("Two switches in Android's settings. Find ${AppConfig.appName} there, turn it on and come back."),
          _Permission(
            icon: Icons.visibility_outlined,
            title: 'See which app is open',
            why: 'Android calls it "Usage access". ${AppConfig.appName} compares the open app with your list and '
                'forgets it at once. Nothing is stored or sent.',
            on: a?.usage ?? false,
            onOpen: () => _open('usage'),
          ),
          _Permission(
            icon: Icons.layers_outlined,
            title: 'Show the lock page',
            why: 'Android calls it "Display over other apps". It is used for one thing: the page in front of an '
                'app you locked.',
            on: a?.overlay ?? false,
            onOpen: () => _open('overlay'),
          ),
          if (canLock && !a!.alarm)
            _Permission(
              icon: Icons.alarm,
              title: 'Start on time',
              why: 'Android calls it "Alarms & reminders". Without it, a lock can start late while ${AppConfig.appName} is closed.',
              on: false,
              onOpen: () => _open('alarm'),
            ),
          if (canLock)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            )
          else
            const SettingsNote(
              'A switch is grey? Open the App info page of ${AppConfig.appName}, tap the three dots, choose '
              '"Allow restricted settings" and try again.',
            ),
          const SettingsNote('While an app is locked, a quiet notification says so, if notifications are on. It goes away when all is done.'),
        ],
      ),
    );
  }
}

class _Permission extends StatelessWidget {
  const _Permission({
    required this.icon,
    required this.title,
    required this.why,
    required this.on,
    required this.onOpen,
  });

  final IconData icon;
  final String title;
  final String why;
  final bool on;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: t.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(title, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
                if (on) Icon(Icons.check_circle_rounded, color: t.colorScheme.primary, semanticLabel: 'On'),
              ],
            ),
            const SizedBox(height: 8),
            Text(why, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
            if (!on) ...[
              const SizedBox(height: 12),
              FilledButton(onPressed: onOpen, child: const Text('Turn on')),
            ],
          ],
        ),
      ),
    );
  }
}
