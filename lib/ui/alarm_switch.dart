import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../services/notifications.dart';
import 'common.dart';

/// The same words everywhere a reminder can become an alarm.
const ringLabel = 'Ring like an alarm';

/// Asks Android for what an alarm needs, and says so when it can't ring.
Future<bool> allowAlarm(BuildContext context) async {
  final ok = await NotificationService.ensureAlarmPermissions(context, context.read<AppState>());
  if (!ok && context.mounted) {
    showSnack(context, "Without that permission it can't ring. A normal reminder still works.");
  }
  return ok && context.mounted;
}

class AlarmSwitch extends StatelessWidget {
  const AlarmSwitch({super.key, required this.value, required this.onChanged, this.contentPadding});

  final bool value;
  final ValueChanged<bool> onChanged;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: contentPadding,
        title: const Text(ringLabel),
        subtitle: const Text('Sound and vibration until you stop it, also in silent mode'),
        value: value,
        onChanged: (on) async {
          if (!on || await allowAlarm(context)) onChanged(on);
        },
      );
}
