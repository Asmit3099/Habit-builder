import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../logic/feedback.dart';
import '../services/native_bridge.dart';
import '../ui/common.dart';

/// Lets the user write to the developer. The app is offline, so the message
/// goes out through the user's own email app, and only if they press send there.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  /// Kept while the app runs, so leaving the screen doesn't lose the text.
  static String _draft = '';

  final _message = TextEditingController(text: _draft);
  FeedbackKind _kind = FeedbackKind.idea;
  bool _includeDetails = true;
  bool _showError = false;

  static const _icons = {
    FeedbackKind.idea: Icons.lightbulb_outline,
    FeedbackKind.problem: Icons.bug_report_outlined,
    FeedbackKind.question: Icons.help_outline,
    FeedbackKind.praise: Icons.favorite_border,
  };

  @override
  void initState() {
    super.initState();
    _message.addListener(() {
      _draft = _message.text;
      if (_showError && _message.text.trim().isNotEmpty) setState(() => _showError = false);
    });
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  ({String subject, String body})? _compose() {
    if (_message.text.trim().isEmpty) {
      setState(() => _showError = true);
      return null;
    }
    return composeFeedback(
      kind: _kind,
      message: _message.text,
      details: _includeDetails ? NativeBridge.info.summary : null,
    );
  }

  Future<void> _email() async {
    final mail = _compose();
    if (mail == null) return;
    FocusScope.of(context).unfocus();
    final opened = await NativeBridge.sendEmail(
      to: AppConfig.feedbackEmail,
      subject: mail.subject,
      body: mail.body,
    );
    if (!mounted) return;
    if (opened) {
      _draft = '';
      showSnack(context, 'Thank you! Press send in your email app to finish.');
    } else {
      await _copy(noEmailApp: true);
    }
  }

  Future<void> _copy({bool noEmailApp = false}) async {
    final mail = _compose();
    if (mail == null) return;
    await Clipboard.setData(ClipboardData(text: mail.body));
    if (!mounted) return;
    showSnack(
      context,
      '${noEmailApp ? 'No email app found. ' : ''}Message copied. Send it to ${AppConfig.feedbackEmail}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dim = t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(title: const Text('Send feedback')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('Every message is read by the person who makes this app.', style: t.textTheme.bodyMedium),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final k in FeedbackKind.values)
                ChoiceChip(
                  avatar: Icon(_icons[k], size: 18),
                  label: Text(k.label),
                  selected: _kind == k,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _message,
            minLines: 5,
            maxLines: 12,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              labelText: 'Your message',
              alignLabelWithHint: true,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              hintText: _kind.hint,
              hintMaxLines: 3,
              errorText: _showError ? 'Write a short message first' : null,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include app and phone details'),
            subtitle: Text(NativeBridge.info.summary),
            value: _includeDetails,
            onChanged: (v) => setState(() => _includeDetails = v),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _email,
            icon: const Icon(Icons.mail_outline),
            label: const Text('Continue in email'),
          ),
          const SizedBox(height: 4),
          TextButton(onPressed: _copy, child: const Text('Copy message instead')),
          const SizedBox(height: 8),
          Text(
            'Opens your email app with the message filled in. You can add a screenshot there. '
            'Nothing is sent until you press send.',
            textAlign: TextAlign.center,
            style: dim,
          ),
        ],
      ),
    );
  }
}
