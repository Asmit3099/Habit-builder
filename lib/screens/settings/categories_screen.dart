import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../models/models.dart';
import '../../ui/common.dart';
import '../../ui/habit_form.dart' show askText, categoryIcon, categoryPresets;
import '../../ui/settings_ui.dart';

/// Add, rename, reorder and delete categories. Their order is the order of
/// the chips on the Habits tab.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final categories = state.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: categories.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _add(context, state),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
      body: categories.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: Icons.label_outline,
                  title: 'No categories yet',
                  message: 'Sort your habits into groups such as Morning or Health, and filter them on the Habits tab.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => _add(context, state),
                      icon: const Icon(Icons.add),
                      label: const Text('Add a category'),
                    ),
                  ],
                ),
              ),
            )
          : ReorderableListView.builder(
              padding: settingsPadding(context) + const EdgeInsets.fromLTRB(12, 8, 12, 72),
              footer: const SettingsNote('Drag to change the order. A category shows on the Habits tab once a habit uses it.'),
              buildDefaultDragHandles: false,
              itemCount: categories.length,
              onReorderItem: state.reorderCategories,
              itemBuilder: (context, i) => _row(context, state, categories[i], i),
            ),
    );
  }

  Widget _row(BuildContext context, AppState state, HabitCategory c, int i) {
    final t = Theme.of(context);
    final count = state.habitsIn(c).length;
    return Card(
      key: ValueKey(c.id),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 16, right: 4),
        leading: Icon(categoryIcon(c.icon), color: t.colorScheme.primary),
        title: Text(c.name),
        subtitle: Text(switch (count) { 0 => 'No habits', 1 => '1 habit', _ => '$count habits' }),
        onTap: () => _rename(context, state, c),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Delete ${c.name}',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(context, state, c, count),
            ),
            ReorderableDragStartListener(
              index: i,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(Icons.drag_handle, semanticLabel: 'Move ${c.name}'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _maxLength = 16;

  Future<void> _add(BuildContext context, AppState state) async {
    final name = await askText(context, title: 'New category', hint: 'e.g. Family', maxLength: _maxLength);
    if (name == null) return;
    if (state.hasCategoryNamed(name)) {
      if (context.mounted) showSnack(context, 'You already have "$name".');
      return;
    }
    final preset = categoryPresets.where((p) => p.$1.toLowerCase() == name.toLowerCase());
    await state.categoryNamed(name, preset.isEmpty ? 'custom' : preset.first.$2);
  }

  Future<void> _rename(BuildContext context, AppState state, HabitCategory c) async {
    final name = await askText(context,
        title: 'Rename category', hint: 'e.g. Family', maxLength: _maxLength, initial: c.name, action: 'Rename');
    if (name == null || name == c.name) return;
    if (!await state.renameCategory(c, name) && context.mounted) {
      showSnack(context, 'You already have "$name".');
    }
  }

  Future<void> _delete(BuildContext context, AppState state, HabitCategory c, int count) async {
    final ok = count == 0 ||
        await confirm(
          context,
          title: 'Delete "${c.name}"?',
          message: count == 1
              ? 'Its habit stays, without a category.'
              : 'Its $count habits stay, without a category.',
        );
    if (ok) await state.deleteCategory(c);
  }
}
