import 'package:agecalculator/models/install_record.dart';

/// One slice of a split (a version, a language) and how many installs it has.
final class StatSlice {
  const StatSlice(this.label, this.count);

  final String label;
  final int count;

  @override
  bool operator ==(Object other) =>
      other is StatSlice && other.label == label && other.count == count;

  @override
  int get hashCode => Object.hash(label, count);

  @override
  String toString() => '$label: $count';
}

/// New installs on one calendar day.
final class DayCount {
  const DayCount(this.day, this.count);

  /// Midnight of that day, as a UTC-flagged calendar date.
  final DateTime day;
  final int count;
}

/// What the owner's Overview shows, computed from the install records.
///
/// Pure: the same records, time and offset always give the same numbers.
/// Days are calendar days in the owner's time zone ([utcOffset]).
final class AdminStats {
  const AdminStats({
    required this.total,
    required this.newToday,
    required this.newWeek,
    required this.newMonth,
    required this.activeToday,
    required this.activeWeek,
    required this.activeMonth,
    required this.returned,
    required this.versions,
    required this.languages,
    required this.newByDay,
    required this.activeBuilds,
  });

  /// How many days [newByDay] covers, ending today.
  static const seriesDays = 14;

  factory AdminStats.from(
    Iterable<InstallRecord> installs, {
    required DateTime now,
    Duration? utcOffset,
  }) {
    final offset = utcOffset ?? now.timeZoneOffset;
    final today = _day(now, offset);

    var total = 0;
    var newToday = 0, newWeek = 0, newMonth = 0;
    var activeToday = 0, activeWeek = 0, activeMonth = 0;
    var returned = 0;
    final versions = <String, int>{};
    final languages = <String, int>{};
    final newPerDay = <int, int>{};
    final activeBuilds = <int>[];

    for (final install in installs) {
      total++;
      // A clock that was wrong can put a time in the future; count it as
      // today instead of nowhere.
      final firstAgo = _daysAgo(today, _day(install.firstSeen, offset));
      final lastAgo = _daysAgo(today, _day(install.lastSeen, offset));

      if (firstAgo == 0) newToday++;
      if (firstAgo < 7) newWeek++;
      if (firstAgo < 30) newMonth++;
      if (firstAgo < seriesDays) {
        newPerDay[firstAgo] = (newPerDay[firstAgo] ?? 0) + 1;
      }

      if (lastAgo == 0) activeToday++;
      if (lastAgo < 7) activeWeek++;
      if (lastAgo < 30) {
        activeMonth++;
        activeBuilds.add(install.build);
        final version = versionLabel(install.version, install.build);
        versions[version] = (versions[version] ?? 0) + 1;
        final lang = install.lang.isEmpty ? 'unknown' : install.lang;
        languages[lang] = (languages[lang] ?? 0) + 1;
      }

      if (lastAgo < firstAgo) returned++;
    }

    return AdminStats(
      total: total,
      newToday: newToday,
      newWeek: newWeek,
      newMonth: newMonth,
      activeToday: activeToday,
      activeWeek: activeWeek,
      activeMonth: activeMonth,
      returned: returned,
      versions: _sorted(versions),
      languages: _sorted(languages),
      newByDay: [
        for (var ago = seriesDays - 1; ago >= 0; ago--)
          DayCount(today.subtract(Duration(days: ago)), newPerDay[ago] ?? 0),
      ],
      activeBuilds: List.unmodifiable(activeBuilds),
    );
  }

  /// Every install that ever reported and was not deleted.
  final int total;

  /// Installs that first reported today / in the last 7 / 30 days.
  final int newToday;
  final int newWeek;
  final int newMonth;

  /// Installs that last reported today / in the last 7 / 30 days.
  final int activeToday;
  final int activeWeek;
  final int activeMonth;

  /// Installs that opened the app again on a later day than their first.
  final int returned;

  /// Installs active in the last 30 days, by app version, largest first.
  final List<StatSlice> versions;

  /// Installs active in the last 30 days, by phone language, largest first.
  final List<StatSlice> languages;

  /// New installs for each of the last [seriesDays] days, oldest first.
  final List<DayCount> newByDay;

  /// The build number of every install active in the last 30 days.
  final List<int> activeBuilds;

  /// Share of installs that came back on a later day, 0–100.
  int get returnedPercent => percent(returned, total);

  /// How many installs active in the last 30 days run a build older than
  /// [build]: the ones a forced update to [build] would stop.
  int activeBelow(int build) => activeBuilds.where((b) => b < build).length;

  static String versionLabel(String version, int build) {
    if (version.isEmpty) return build > 0 ? 'build $build' : 'unknown';
    return build > 0 ? '$version ($build)' : version;
  }

  /// [part] of [whole] as a whole percentage; 0 when there is no whole.
  static int percent(int part, int whole) =>
      whole <= 0 ? 0 : (part * 100 / whole).round();

  static DateTime _day(DateTime time, Duration offset) {
    final local = time.toUtc().add(offset);
    return DateTime.utc(local.year, local.month, local.day);
  }

  static int _daysAgo(DateTime today, DateTime day) {
    final days = today.difference(day).inDays;
    return days < 0 ? 0 : days;
  }

  static List<StatSlice> _sorted(Map<String, int> counts) {
    final slices = [
      for (final entry in counts.entries) StatSlice(entry.key, entry.value),
    ];
    slices.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.label.compareTo(b.label);
    });
    return List.unmodifiable(slices);
  }
}
