import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../services/notifications.dart';
import '../ui/common.dart';
import '../utils/dates.dart';

/// CHR-4: ready-made chores, added in one tap.
const List<String> choreTemplates = [
  'Laundry',
  'Fold and put away clothes',
  'Change bedsheets',
  'Dusting',
  'Vacuum or sweep floors',
  'Mop floors',
  'Clean bathroom',
  'Clean kitchen counters',
  'Clean the fridge',
  'Take out trash and recycling',
  'Groceries',
  'Meal prep for the week',
  'Water plants',
  'Iron clothes',
  'Wipe mirrors and windows',
  'Declutter one shelf',
  'Pay bills',
  'Wash dishes and dish rack',
  'Clean shoes',
  'Plan next week',
];

class ChoresScreen extends StatelessWidget {
  const ChoresScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final lists = state.choreLists;
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly chores')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'chores-fab',
        onPressed: () => showChoreListEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('New list'),
      ),
      body: lists.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: Icons.cleaning_services_outlined,
                  title: 'Chores that reset every week',
                  message: 'Make a list for your weekend chores. Ticks clear automatically '
                      'at the start of each week, and you can see last week\'s score.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => showChoreListEditor(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Create a chore list'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
              children: [
                for (final l in lists) ChoreListCard(list: l),
              ],
            ),
    );
  }
}

class ChoreListCard extends StatelessWidget {
  const ChoreListCard({super.key, required this.list});

  final ChoreList list;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final items = state.choresOf(list);
    final done = items.where((c) => c.doneThisWeek).length;
    final last = state.lastWeekSummary(list);
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: Text(list.name, style: t.textTheme.titleMedium),
              subtitle: Text([
                weekdaysLabel(list.weekdays, state.weekStartDay),
                if (list.reminderTime != null) 'reminder ${formatMinutes(list.reminderTime!)}',
              ].join(' · ')),
              trailing: IconButton(
                tooltip: 'Manage list',
                icon: const Icon(Icons.edit_note),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ChoreListScreen(listId: list.id!)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: items.isEmpty ? 0 : done / items.length,
                        minHeight: 8,
                        semanticsLabel: 'This week',
                        semanticsValue: '$done of ${items.length} done',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('$done/${items.length} this week'),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: items.isNotEmpty && done == items.length
                  ? Container(
                      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: t.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(children: [
                        Icon(Icons.emoji_events_outlined, color: t.colorScheme.onPrimaryContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('All done this week! Ticks reset at the start of next week.',
                              style: TextStyle(color: t.colorScheme.onPrimaryContainer)),
                        ),
                      ]),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text(
                last == null ? 'Last week: no score yet' : 'Last week: ${last.done}/${last.total} done',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add chores'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ChoreListScreen(listId: list.id!)),
                  ),
                ),
              ),
            for (final c in items) ChoreTile(chore: c),
          ],
        ),
      ),
    );
  }
}

class ChoreTile extends StatelessWidget {
  const ChoreTile({super.key, required this.chore});

  final Chore chore;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return ListTile(
      dense: false,
      contentPadding: const EdgeInsets.only(left: 4, right: 16),
      leading: TickButton(
        done: chore.doneThisWeek,
        label: chore.doneThisWeek ? '${chore.title}, done this week. Tap to undo' : 'Mark ${chore.title} done',
        onTap: () => state.toggleChore(chore),
      ),
      title: Text(
        chore.title,
        style: TextStyle(
          decoration: chore.doneThisWeek ? TextDecoration.lineThrough : null,
          color: chore.doneThisWeek ? Theme.of(context).colorScheme.onSurfaceVariant : null,
        ),
      ),
      onTap: () => state.toggleChore(chore),
    );
  }
}

/// Manage one list: add, rename, delete and drag to reorder (CHR-5).
class ChoreListScreen extends StatefulWidget {
  const ChoreListScreen({super.key, required this.listId});

  final int listId;

  @override
  State<ChoreListScreen> createState() => _ChoreListScreenState();
}

class _ChoreListScreenState extends State<ChoreListScreen> {
  final _add = TextEditingController();

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  Future<void> _addChore(AppState state, ChoreList list) async {
    final text = _add.text.trim();
    if (text.isEmpty) return;
    _add.clear();
    await state.addChore(list, text);
  }

  Future<void> _rename(BuildContext context, Chore c) async {
    final ctrl = TextEditingController(text: c.title);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename chore'),
        content: TextField(controller: ctrl, autofocus: true, textCapitalization: TextCapitalization.sentences),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Save')),
        ],
      ),
    );
    ctrl.dispose();
    if (v != null && v.trim().isNotEmpty && context.mounted) {
      await context.read<AppState>().renameChore(c, v);
    }
  }

  void _templates(BuildContext context, ChoreList list) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => Consumer<AppState>(
        builder: (ctx, state, _) {
          final existing = state.choresOf(list).map((c) => c.title.toLowerCase()).toSet();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tap to add', style: Theme.of(ctx).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in choreTemplates)
                            existing.contains(t.toLowerCase())
                                ? Chip(
                                    avatar: const Icon(Icons.check, size: 18),
                                    label: Text(t),
                                  )
                                : ActionChip(
                                    avatar: const Icon(Icons.add, size: 18),
                                    label: Text(t),
                                    onPressed: () => state.addChore(list, t),
                                  ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    ChoreList? list;
    for (final l in state.choreLists) {
      if (l.id == widget.listId) list = l;
    }
    if (list == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('List deleted')));
    }
    final l = list;
    final items = state.choresOf(l);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.name),
        actions: [
          IconButton(
            tooltip: 'List settings',
            icon: const Icon(Icons.tune),
            onPressed: () => showChoreListEditor(context, list: l),
          ),
          IconButton(
            tooltip: 'Delete list',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(context,
                  title: 'Delete list?',
                  message: 'This deletes "${l.name}", its chores and past scores.');
              if (ok) {
                await state.deleteChoreList(l);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _add,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addChore(state, l),
                    decoration: const InputDecoration(
                      hintText: 'Add a chore',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Add chore',
                  icon: const Icon(Icons.add),
                  onPressed: () => _addChore(state, l),
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextButton.icon(
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('Add from templates'),
                onPressed: () => _templates(context, l),
              ),
            ),
          ),
          if (items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('Drag the handle to reorder.',
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.only(bottom: 32),
              itemCount: items.length,
              onReorderItem: (a, b) => state.reorderChores(l, a, b),
              itemBuilder: (ctx, i) {
                final c = items[i];
                return ListTile(
                  key: ValueKey('chore-${c.id}'),
                  contentPadding: const EdgeInsets.only(left: 4, right: 4),
                  leading: TickButton(
                    done: c.doneThisWeek,
                    label: c.doneThisWeek ? '${c.title}, done' : 'Mark ${c.title} done',
                    onTap: () => state.toggleChore(c),
                  ),
                  title: Text(c.title),
                  onTap: () => _rename(context, c),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Delete ${c.title}',
                        icon: const Icon(Icons.close),
                        onPressed: () => state.deleteChore(c),
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(12),
                          child: Icon(Icons.drag_handle, semanticLabel: 'Drag to reorder'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Create or edit a chore list's name, days (CHR-1) and reminder (REM-2).
Future<ChoreList?> showChoreListEditor(BuildContext context, {ChoreList? list}) {
  return showModalBottomSheet<ChoreList>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _ChoreListEditor(list: list),
  );
}

class _ChoreListEditor extends StatefulWidget {
  const _ChoreListEditor({this.list});

  final ChoreList? list;

  @override
  State<_ChoreListEditor> createState() => _ChoreListEditorState();
}

class _ChoreListEditorState extends State<_ChoreListEditor> {
  late final TextEditingController _name;
  late int _days;
  int? _reminder;
  bool _reminderTouched = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _name = TextEditingController(text: widget.list?.name ?? 'Weekend chores');
    _days = widget.list?.weekdays ?? weekendMask;
    _reminder = widget.list == null ? state.choreReminderDefault : widget.list!.reminderTime;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _days == 0) {
      showSnack(context, name.isEmpty ? 'Give the list a name.' : 'Pick at least one day.');
      return;
    }
    final state = context.read<AppState>();
    if (_reminder != null && (widget.list == null || _reminderTouched)) {
      final ok = await NotificationService.ensureReminderPermissions(context, state);
      if (!ok && mounted) {
        showSnack(context, 'Notifications are off, so the chore reminder will not show.');
      }
    }
    final l = widget.list ?? ChoreList(name: name);
    l
      ..name = name
      ..weekdays = _days
      ..reminderTime = _reminder;
    final saved = await state.saveChoreList(l);
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.pop(saved);
    if (widget.list == null) {
      nav.push(MaterialPageRoute(builder: (_) => ChoreListScreen(listId: saved.id!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final weekStart = context.select<AppState, int>((s) => s.weekStartDay);
    return Padding(
      padding: EdgeInsets.only(left: 16, right: 16, bottom: MediaQuery.viewInsetsOf(context).bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.list == null ? 'New chore list' : 'List settings',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              autofocus: widget.list == null,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
            ),
            Text('Chore days', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            WeekdayPicker(mask: _days, weekStartDay: weekStart, onChanged: (m) => setState(() => _days = m)),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reminder on chore days'),
              subtitle: Text(_reminder == null ? 'Off' : formatMinutes(_reminder!)),
              value: _reminder != null,
              onChanged: (v) async {
                _reminderTouched = true;
                if (!v) {
                  setState(() => _reminder = null);
                  return;
                }
                final t = await pickTime(context, context.read<AppState>().choreReminderDefault);
                if (t != null) setState(() => _reminder = t);
              },
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _save, child: Text(widget.list == null ? 'Create list' : 'Save')),
          ],
        ),
      ),
    );
  }
}
