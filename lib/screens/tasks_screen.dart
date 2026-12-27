import 'package:flutter/material.dart';

import '../ui/common.dart';
import 'chores_screen.dart';
import 'home_actions.dart';
import 'todos_screen.dart';

/// To-dos and weekly chores, one swipe apart.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, required this.choresOpen});

  /// Set to true while Chores is showing, so the add button matches.
  final ValueNotifier<bool> choresOpen;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.choresOpen.value ? 1 : 0,
  )
    ..addListener(() => widget.choresOpen.value = _tabs.index == 1);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks'),
        actions: homeActions(context),
        bottom: TabBar(
          controller: _tabs,
          textScaler: tabTextScaler(context),
          tabs: [
            // Shrinks instead of being cut off at large text sizes.
            for (final name in const ['To-dos', 'Weekly chores'])
              Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name))),
          ],
        ),
      ),
      body: TabBarView(controller: _tabs, children: const [TodosView(), ChoresView()]),
    );
  }
}
