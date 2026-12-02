import 'package:agecalculator/engine/admin_stats.dart';
import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/screens/admin/admin_overview_tab.dart';
import 'package:agecalculator/state/admin_controller.dart';
import 'package:agecalculator/widgets/glass.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum _Filter { open, done, all }

/// The feedback inbox: what users sent, newest first.
class AdminFeedbackTab extends StatefulWidget {
  const AdminFeedbackTab({super.key, required this.admin});

  final AdminController admin;

  @override
  State<AdminFeedbackTab> createState() => _AdminFeedbackTabState();
}

class _AdminFeedbackTabState extends State<AdminFeedbackTab>
    with AutomaticKeepAliveClientMixin {
  _Filter _filter = _Filter.open;

  @override
  bool get wantKeepAlive => true;

  AdminController get _admin => widget.admin;

  @override
  void initState() {
    super.initState();
    // After this frame: loading notifies the console, which is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _admin.feedback.value == null) _admin.loadFeedback();
    });
  }

  void _show(String? problem) {
    if (problem == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(problem)));
  }

  Future<void> _toggle(FeedbackItem item) async {
    _show(await _admin.updateFeedback(item, done: !item.done, note: item.note));
  }

  Future<void> _editNote(FeedbackItem item) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(initial: item.note),
    );
    if (note == null) return;
    _show(await _admin.updateFeedback(item, done: item.done, note: note));
  }

  Future<void> _delete(FeedbackItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this feedback?'),
        content: const Text("It is removed for good. This can't be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    _show(await _admin.deleteFeedback(item));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final loaded = _admin.feedback;
    final all = loaded.value;
    final shown = [
      for (final item in all ?? const <FeedbackItem>[])
        if (_filter == _Filter.all || item.done == (_filter == _Filter.done))
          item,
    ];
    final open = all?.where((item) => !item.done).length ?? 0;

    return RefreshIndicator(
      onRefresh: _admin.loadFeedback,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SegmentedButton<_Filter>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: _Filter.open,
                  label: Text(open == 0 ? 'Open' : 'Open ($open)'),
                ),
                const ButtonSegment(value: _Filter.done, label: Text('Done')),
                const ButtonSegment(value: _Filter.all, label: Text('All')),
              ],
              selected: {_filter},
              onSelectionChanged: (selection) =>
                  setState(() => _filter = selection.single),
            ),
          ),
          const SizedBox(height: 16),
          if (loaded.error case final error?) AdminNotice(error),
          if (all == null && loaded.loading)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (all != null && shown.isEmpty)
            AdminNotice(switch (_filter) {
              _Filter.open => 'Nothing waiting.',
              _Filter.done => 'Nothing marked done yet.',
              _Filter.all => 'No feedback yet.',
            }),
          for (final item in shown)
            _FeedbackCard(
              item: item,
              onToggle: () => _toggle(item),
              onNote: () => _editNote(item),
              onDelete: () => _delete(item),
            ),
        ],
      ),
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({
    required this.item,
    required this.onToggle,
    required this.onNote,
    required this.onDelete,
  });

  final FeedbackItem item;
  final VoidCallback onToggle;
  final VoidCallback onNote;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final when = DateFormat('d MMM y, HH:mm').format(item.at.toLocal());
    final from = [
      AdminStats.versionLabel(item.version, item.build),
      if (item.lang.isNotEmpty) item.lang,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${item.kind.label}${item.done ? ' · done' : ''}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              SelectableText(item.text),
              const SizedBox(height: 6),
              Text('$when · $from', style: muted),
              if (item.note.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Note: ${item.note}', style: theme.textTheme.bodySmall),
              ],
              OverflowBar(
                alignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: onToggle,
                    child: Text(item.done ? 'Reopen' : 'Mark done'),
                  ),
                  TextButton(
                    onPressed: onNote,
                    child: Text(item.note.isEmpty ? 'Add note' : 'Edit note'),
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Owns its text controller, so it is disposed only after the dialog has
/// finished closing.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.initial});

  final String initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _note = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Private note'),
      // As wide as the dialog allows, not just as wide as the hint.
      content: SizedBox(
        width: 400,
        child: TextField(
          controller: _note,
          autofocus: true,
          maxLength: FeedbackItem.maxNote,
          maxLines: 4,
          minLines: 2,
          decoration: const InputDecoration(
            hintText: 'Only you see this',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_note.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
