import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:agecalculator/state/backend_controller.dart';
import 'package:flutter/material.dart';

const double _maxContentWidth = 720;

/// Lets the user send a note to the developer. Only what is typed here is
/// sent, with the app version and the phone's language.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, required this.backend});

  final BackendController backend;

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _text = TextEditingController();
  FeedbackKind _kind = FeedbackKind.idea;
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  FeedbackDraft get _draft => FeedbackDraft(kind: _kind, text: _text.text);

  Future<void> _send() async {
    final draft = _draft;
    if (!draft.isValid || _sending) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _sending = true);
    String message;
    var sent = false;
    try {
      await widget.backend.sendFeedback(draft);
      sent = true;
      message = 'Thanks! Your feedback was sent.';
    } on BackendOffline {
      message = 'No connection. Check the internet and try again.';
    } on BackendException {
      message = "Couldn't send. Please try again.";
    }
    if (!mounted) return;
    setState(() => _sending = false);
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
    if (sent) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Send feedback')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SegmentedButton<FeedbackKind>(
                    showSelectedIcon: false,
                    segments: [
                      for (final kind in FeedbackKind.values)
                        ButtonSegment(value: kind, label: Text(kind.label)),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (selection) =>
                        setState(() => _kind = selection.single),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _text,
                  maxLength: FeedbackDraft.maxLength,
                  minLines: 5,
                  maxLines: 12,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Your message',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Only this message is sent, with the app version and your '
                  "phone's language. Your events and dates are never sent. "
                  "Please don't include personal details: the developer "
                  "can't reply here.",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _draft.isValid && !_sending ? _send : null,
                  icon: const Icon(Icons.send_rounded),
                  label: Text(_sending ? 'Sending…' : 'Send'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
