import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/services/link_opener.dart';
import 'package:agecalculator/state/backend_controller.dart';
import 'package:agecalculator/widgets/glass.dart';
import 'package:flutter/material.dart';

/// The cards the backend can put at the top of the Upcoming and Age tabs:
/// an available update, the owner's announcement, and the one-time
/// statistics question. Takes no space when there is nothing to say.
class BackendNotices extends StatelessWidget {
  const BackendNotices({
    super.key,
    required this.backend,
    this.openLink = openLinkExternally,
  });

  final BackendController backend;
  final LinkOpener openLink;

  Future<void> _open(BuildContext context, Uri link) async {
    final messenger = ScaffoldMessenger.of(context);
    if (await openLink(link)) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text("Couldn't open the link.")));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: backend,
      builder: (context, _) {
        final notice = backend.notice;
        final link = notice?.link;
        final cards = [
          if (backend.update == UpdateState.available)
            _NoticeCard(
              icon: Icons.system_update_rounded,
              title: 'Update available',
              body: 'A newer version of Age Calculator is on Google Play.',
              actions: [
                TextButton(
                  onPressed: () => _open(context, playStoreLink),
                  child: const Text('Update'),
                ),
              ],
            ),
          if (notice != null)
            _NoticeCard(
              icon: Icons.campaign_rounded,
              title: notice.title,
              body: notice.body,
              actions: [
                TextButton(
                  onPressed: backend.dismissNotice,
                  child: const Text('Close'),
                ),
                if (link != null)
                  TextButton(
                    onPressed: () => _open(context, Uri.parse(link)),
                    child: const Text('Open'),
                  ),
              ],
            ),
          if (backend.askStats)
            _NoticeCard(
              icon: Icons.insights_rounded,
              title: 'Share anonymous statistics?',
              body:
                  'Helps the developer see how many people use Age '
                  "Calculator: the app version, your phone's language and "
                  'the days the app was opened. Never your events, dates or '
                  'contacts. You can change this in Settings.',
              actions: [
                TextButton(
                  onPressed: () => backend.setShareStats(false),
                  child: const Text('No thanks'),
                ),
                TextButton(
                  onPressed: () => backend.setShareStats(true),
                  child: const Text('Yes, share'),
                ),
              ],
            ),
        ];
        if (cards.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: cards,
        );
      },
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, color: theme.colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (body.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(body, style: theme.textTheme.bodyMedium),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              OverflowBar(alignment: MainAxisAlignment.end, children: actions),
            ],
          ),
        ),
      ),
    );
  }
}
