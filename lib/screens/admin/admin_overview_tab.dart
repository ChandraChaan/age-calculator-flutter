import 'package:agecalculator/engine/admin_stats.dart';
import 'package:agecalculator/state/admin_controller.dart';
import 'package:agecalculator/widgets/glass.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Installs, active installs and the version and language splits, from the
/// anonymous install records.
class AdminOverviewTab extends StatefulWidget {
  const AdminOverviewTab({super.key, required this.admin});

  final AdminController admin;

  @override
  State<AdminOverviewTab> createState() => _AdminOverviewTabState();
}

class _AdminOverviewTabState extends State<AdminOverviewTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // After this frame: loading notifies the console, which is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.admin.stats.value == null) {
        widget.admin.loadStats();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final loaded = widget.admin.stats;
    final stats = loaded.value;
    return RefreshIndicator(
      onRefresh: widget.admin.loadStats,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (loaded.error case final error?) AdminNotice(error),
          if (stats == null && loaded.loading)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (stats != null) ..._content(context, stats),
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context, AdminStats stats) {
    if (stats.total == 0) {
      return const [
        AdminNotice(
          'No installs have reported yet. An install is counted once its '
          'user agrees to share anonymous statistics.',
        ),
      ];
    }
    return [
      _Numbers(
        title: 'Installs',
        numbers: [
          ('Counted', stats.total),
          ('New today', stats.newToday),
          ('New, 7 days', stats.newWeek),
          ('New, 30 days', stats.newMonth),
        ],
      ),
      const SizedBox(height: 16),
      _Numbers(
        title: 'Active',
        numbers: [
          ('Today', stats.activeToday),
          ('7 days', stats.activeWeek),
          ('30 days', stats.activeMonth),
        ],
        footnote:
            '${stats.returnedPercent}% of installs opened the app again '
            'on a later day.',
      ),
      const SizedBox(height: 16),
      _NewByDay(days: stats.newByDay),
      const SizedBox(height: 16),
      _Split(
        title: 'App version',
        slices: stats.versions,
        of: stats.activeMonth,
      ),
      const SizedBox(height: 16),
      _Split(
        title: 'Phone language',
        slices: stats.languages,
        of: stats.activeMonth,
      ),
      const SizedBox(height: 16),
      Text(
        'Only installs whose user shares anonymous statistics are counted, '
        'so these numbers are lower than Google Play’s. Splits cover '
        'installs active in the last 30 days.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ];
  }
}

/// A plain message card used by every tab of the console.
class AdminNotice extends StatelessWidget {
  const AdminNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
        margin: EdgeInsets.zero,
        child: Padding(padding: const EdgeInsets.all(16), child: Text(message)),
      ),
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers({required this.title, required this.numbers, this.footnote});

  final String title;
  final List<(String, int)> numbers;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CardTitle(title),
            const SizedBox(height: 12),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                for (final (label, value) in numbers)
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$value',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (footnote case final footnote?) ...[
              const SizedBox(height: 12),
              Text(footnote, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _NewByDay extends StatelessWidget {
  const _NewByDay({required this.days});

  final List<DayCount> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final most = days.fold(
      0,
      (most, day) => day.count > most ? day.count : most,
    );
    final format = DateFormat('d MMM');
    return GlassCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CardTitle('New installs, last ${days.length} days'),
            const SizedBox(height: 12),
            Semantics(
              label: [
                for (final day in days)
                  if (day.count > 0) '${format.format(day.day)}: ${day.count}',
              ].join(', '),
              child: ExcludeSemantics(
                child: SizedBox(
                  height: 72,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final day in days)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: FractionallySizedBox(
                              heightFactor: most == 0
                                  ? 0.03
                                  : (day.count / most).clamp(0.03, 1.0),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: day.count == 0
                                      ? theme.colorScheme.outlineVariant
                                      : theme.colorScheme.primary,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  format.format(days.first.day),
                  style: theme.textTheme.bodySmall,
                ),
                Text('most in a day: $most', style: theme.textTheme.bodySmall),
                Text('today', style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Split extends StatelessWidget {
  const _Split({required this.title, required this.slices, required this.of});

  final String title;
  final List<StatSlice> slices;
  final int of;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CardTitle(title),
            const SizedBox(height: 8),
            if (slices.isEmpty)
              Text(
                'Nothing in the last 30 days.',
                style: theme.textTheme.bodySmall,
              ),
            for (final slice in slices)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(slice.label)),
                          Text(
                            '${slice.count} · '
                            '${AdminStats.percent(slice.count, of)}%',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: of <= 0 ? 0 : slice.count / of,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
