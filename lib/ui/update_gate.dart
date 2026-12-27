import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/app_update.dart';
import 'common.dart';

/// Looks for a mandatory update on start and on every return to the app.
/// Goes above the MaterialApp, so it hears the back button first.
class UpdateWatcher extends StatefulWidget {
  const UpdateWatcher({super.key, required this.update, required this.child});

  final AppUpdate update;
  final Widget child;

  @override
  State<UpdateWatcher> createState() => _UpdateWatcherState();
}

class _UpdateWatcherState extends State<UpdateWatcher> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // After the first frame, so the start stays fast.
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.update.check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.update.check();
  }

  /// Back leaves the app instead of closing pages behind [UpdateScreen].
  @override
  Future<bool> didPopRoute() async {
    if (!widget.update.blocked) return false;
    await SystemNavigator.pop();
    return true;
  }

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider.value(value: widget.update, child: widget.child);
}

/// Covers [child] with [UpdateScreen] while an update is needed. The pages
/// below stay as they are.
class UpdateGate extends StatelessWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final update = context.watch<AppUpdate?>();
    final blocked = update?.blocked ?? false;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(excluding: blocked, child: Offstage(offstage: blocked, child: child)),
        if (blocked) UpdateScreen(onUpdate: update!.start),
      ],
    );
  }
}

class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key, required this.onUpdate});

  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: EmptyState(
                icon: Icons.system_update_rounded,
                title: 'Update needed',
                message: 'This version of Habit Builder is out of date. Update it to go on. '
                    'Your habits, streaks and settings stay as they are.',
                actions: [FilledButton(onPressed: onUpdate, child: const Text('Update now'))],
              ),
            ),
          ),
        ),
      );
}
