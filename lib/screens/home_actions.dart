import 'package:flutter/material.dart';

import 'settings_screen.dart';
import 'stats_screen.dart';

/// Stats and Settings, in the header of every tab.
List<Widget> homeActions(BuildContext context) => [
      IconButton(
        tooltip: 'Stats',
        icon: const Icon(Icons.insights_outlined),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StatsScreen())),
      ),
      IconButton(
        tooltip: 'Settings',
        icon: const Icon(Icons.settings_outlined),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
      ),
      const SizedBox(width: 4),
    ];
