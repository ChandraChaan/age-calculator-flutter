import 'package:agecalculator/models/app_info.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/screens/admin/admin_overview_tab.dart';
import 'package:agecalculator/state/admin_controller.dart';
import 'package:agecalculator/widgets/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The owner's remote settings: which builds must or may update, and one
/// announcement shown inside the app.
class AdminSettingsTab extends StatefulWidget {
  const AdminSettingsTab({
    super.key,
    required this.admin,
    required this.info,
    this.clock = DateTime.now,
  });

  final AdminController admin;
  final AppInfo info;
  final DateTime Function() clock;

  @override
  State<AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<AdminSettingsTab>
    with AutomaticKeepAliveClientMixin {
  final _minBuild = TextEditingController();
  final _latestBuild = TextEditingController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _link = TextEditingController();
  bool _showNotice = false;
  bool _saving = false;
  String? _problem;

  /// The settings the form was last filled from.
  RemoteSettings? _filledFrom;
  bool _created = false;

  @override
  bool get wantKeepAlive => true;

  AdminController get _admin => widget.admin;

  @override
  void initState() {
    super.initState();
    _admin.addListener(_fill);
    _fill();
    // After this frame: loading notifies the console, which is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_admin.settings.value == null) _admin.loadSettings();
      // The impact line ("N installs would have to update") needs the
      // stats.
      if (_admin.stats.value == null) _admin.loadStats();
    });
    _created = true;
  }

  @override
  void dispose() {
    _created = false;
    _admin.removeListener(_fill);
    for (final field in [_minBuild, _latestBuild, _title, _body, _link]) {
      field.dispose();
    }
    super.dispose();
  }

  /// Fills the form when settings arrive, without overwriting what the
  /// owner is typing on later rebuilds.
  void _fill() {
    final settings = _admin.settings.value;
    if (settings == null || settings == _filledFrom) return;
    _filledFrom = settings;
    _minBuild.text = settings.minBuild == 0 ? '' : '${settings.minBuild}';
    _latestBuild.text = settings.latestBuild == 0
        ? ''
        : '${settings.latestBuild}';
    final notice = settings.notice;
    _showNotice = notice != null;
    _title.text = notice?.title ?? '';
    _body.text = notice?.body ?? '';
    _link.text = notice?.link ?? '';
    // Not while this tab is still being created.
    if (_created) setState(() {});
  }

  int get _min => int.tryParse(_minBuild.text) ?? 0;

  /// What the form says, or null (with [_problem] set) when it is invalid.
  RemoteSettings? _read() {
    final min = _min;
    var latest = int.tryParse(_latestBuild.text) ?? 0;
    if (latest < min) latest = min;

    Notice? notice;
    if (_showNotice) {
      final title = _title.text.trim();
      final body = _body.text.trim();
      final link = _link.text.trim();
      if (title.isEmpty) {
        _problem = 'The announcement needs a title.';
        return null;
      }
      if (link.isNotEmpty && !Notice.isSafeLink(link)) {
        _problem = 'The link must start with https://';
        return null;
      }
      final before = _filledFrom?.notice;
      final unchanged =
          before != null &&
          before.title == title &&
          before.body == body &&
          before.link == (link.isEmpty ? null : link);
      notice = Notice(
        // A new id shows the announcement again to people who closed the
        // previous one.
        id: unchanged
            ? before.id
            : 'n${widget.clock().toUtc().millisecondsSinceEpoch}',
        title: title,
        body: body,
        link: link.isEmpty ? null : link,
      );
    }
    _problem = null;
    return RemoteSettings(minBuild: min, latestBuild: latest, notice: notice);
  }

  Future<void> _publish() async {
    final settings = _read();
    if (settings == null) {
      setState(() {});
      return;
    }
    final locked = _admin.stats.value?.activeBelow(settings.minBuild) ?? 0;
    final locksMe =
        settings.updateFor(widget.info.build) == UpdateState.required;
    final raised = settings.minBuild > (_filledFrom?.minBuild ?? 0);
    if (raised && (locked > 0 || locksMe)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Require build ${settings.minBuild}?'),
          content: Text(
            [
              if (locked > 0)
                '$locked counted ${locked == 1 ? 'install' : 'installs'} '
                    'active in the last 30 days could not use the app until '
                    'they update.',
              if (locksMe)
                'That includes this phone (build ${widget.info.build}).',
              'Make sure build ${settings.minBuild} is live on Google Play '
                  'first.',
            ].join(' '),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Require it'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final problem = await _admin.saveSettings(settings);
    if (!mounted) return;
    setState(() => _saving = false);
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(problem ?? 'Published')));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final loaded = _admin.settings;
    if (loaded.value == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (loaded.error case final error?) ...[
            AdminNotice(error),
            OutlinedButton(
              onPressed: _admin.loadSettings,
              child: const Text('Try again'),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      );
    }

    final stats = _admin.stats.value;
    final wouldLock = stats?.activeBelow(_min);
    final digits = [FilteringTextInputFormatter.digitsOnly];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GlassCard(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Updates', style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'This phone runs build ${widget.info.build}. A build is '
                  'the number after + in the version (1.4.1+10 is build 10).',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _minBuild,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Oldest build allowed',
                    helperText: 'Older builds must update. Empty = no limit.',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_min > 0 && wouldLock != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    wouldLock == 0
                        ? 'No counted active install is older than that.'
                        : '$wouldLock of ${stats!.activeMonth} counted '
                              'active installs would have to update.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: _latestBuild,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  decoration: const InputDecoration(
                    labelText: 'Newest build on Google Play',
                    helperText:
                        'Older builds see "Update available". Empty = off.',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Announcement'),
                  subtitle: const Text(
                    'A card inside the app, until the user closes it',
                  ),
                  value: _showNotice,
                  onChanged: (value) => setState(() => _showNotice = value),
                ),
                if (_showNotice) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _title,
                    maxLength: Notice.maxTitle,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _body,
                    maxLength: Notice.maxBody,
                    minLines: 2,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Message',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _link,
                    maxLength: Notice.maxLink,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Link (optional, https://)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              problem,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _publish,
          icon: const Icon(Icons.publish_rounded),
          label: const Text('Publish'),
        ),
        const SizedBox(height: 12),
        Text(
          'Every install reads these settings when the app opens, whether '
          'or not it shares statistics.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
