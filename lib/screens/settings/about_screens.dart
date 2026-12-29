import 'package:flutter/material.dart';

import '../../config.dart';
import '../../services/native_bridge.dart';
import '../../ui/common.dart';
import '../../ui/settings_ui.dart';
import '../../whats_new.dart';

/// The privacy policy in short, and where to read all of it.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _facts = [
    (Icons.phone_android, 'Your habits, to-dos, chores and focus history are stored only on this phone and in your own '
        'Android backup.'),
    (Icons.cloud_off_outlined, 'There is no account and no server, and the app does not use the internet.'),
    (Icons.visibility_off_outlined, 'No ads, no analytics and no tracking.'),
    (Icons.widgets_outlined, 'Widgets, reminders and alarms show the names of your habits and to-dos, alarms also on '
        'the lock screen. Anyone who sees your screen can read them.'),
    (Icons.lock_outline_rounded, 'App locks are optional. While an app is locked, the open app is compared with your '
        'list and forgotten at once. Which apps you open is never stored or sent.'),
    (Icons.mail_outline, 'Feedback is only sent if you send it yourself from your email app.'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          SettingsGroup(
            children: [
              for (final (icon, text) in _facts)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 22, color: t.colorScheme.primary),
                      const SizedBox(width: 14),
                      Expanded(child: Text(text, style: t.textTheme.bodyMedium)),
                    ],
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Read the full policy'),
              onPressed: () async {
                final ok = await NativeBridge.openUrl(AppConfig.privacyPolicyUrl);
                if (!ok && context.mounted) showSnack(context, 'No browser found.');
              },
            ),
          ),
          const SettingsNote('Opens in your browser: ${AppConfig.privacyPolicyUrl}'),
        ],
      ),
    );
  }
}

class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("What's new")),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          for (final (version, changes) in whatsNew)
            SettingsGroup(
              title: 'Version $version',
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Column(
                    children: [
                      for (final change in changes)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ExcludeSemantics(child: Text('•  ', style: TextStyle(color: t.colorScheme.primary))),
                              Expanded(child: Text(change, style: t.textTheme.bodyMedium)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
