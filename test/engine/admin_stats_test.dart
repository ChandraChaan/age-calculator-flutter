import 'package:agecalculator/engine/admin_stats.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_backend.dart';

void main() {
  // 15 June 2026, 12:00 in India (UTC+5:30).
  final now = DateTime.utc(2026, 6, 15, 6, 30);
  const india = Duration(hours: 5, minutes: 30);

  DateTime daysAgo(int days, {int hour = 6}) =>
      DateTime.utc(2026, 6, 15, hour).subtract(Duration(days: days));

  AdminStats stats(Iterable<dynamic> installs) =>
      AdminStats.from(installs.cast(), now: now, utcOffset: india);

  test('no installs: everything is zero and the series is still 14 days', () {
    final empty = stats(const []);

    expect(empty.total, 0);
    expect(empty.activeMonth, 0);
    expect(empty.returnedPercent, 0);
    expect(empty.versions, isEmpty);
    expect(empty.languages, isEmpty);
    expect(empty.newByDay, hasLength(AdminStats.seriesDays));
    expect(empty.newByDay.every((day) => day.count == 0), isTrue);
    expect(empty.newByDay.last.day, DateTime.utc(2026, 6, 15));
    expect(empty.newByDay.first.day, DateTime.utc(2026, 6, 2));
  });

  test('new and active windows are today, 7 days and 30 days', () {
    final result = stats([
      installRecord('today', firstSeen: daysAgo(0)),
      installRecord('week', firstSeen: daysAgo(6)),
      installRecord('older', firstSeen: daysAgo(7), lastSeen: daysAgo(0)),
      installRecord('month', firstSeen: daysAgo(29), lastSeen: daysAgo(6)),
      installRecord('gone', firstSeen: daysAgo(90), lastSeen: daysAgo(30)),
    ]);

    expect(result.total, 5);
    expect(result.newToday, 1);
    expect(result.newWeek, 2);
    expect(result.newMonth, 4);
    expect(result.activeToday, 2);
    expect(result.activeWeek, 4);
    expect(result.activeMonth, 4);
  });

  test('days are calendar days in the owner’s time zone', () {
    // 14 June 19:00 UTC is already 15 June 00:30 in India.
    final lateEvening = DateTime.utc(2026, 6, 14, 19);
    // 14 June 18:00 UTC is still 14 June 23:30 in India.
    final beforeMidnight = DateTime.utc(2026, 6, 14, 18);

    final inIndia = stats([
      installRecord('a', firstSeen: lateEvening),
      installRecord('b', firstSeen: beforeMidnight),
    ]);
    expect(inIndia.newToday, 1);

    final inUtc = AdminStats.from(
      [
        installRecord('a', firstSeen: lateEvening),
        installRecord('b', firstSeen: beforeMidnight),
      ],
      now: now,
      utcOffset: Duration.zero,
    );
    expect(inUtc.newToday, 0);
  });

  test('a time in the future counts as today, never as nothing', () {
    final result = stats([installRecord('skewed', firstSeen: daysAgo(-2))]);

    expect(result.newToday, 1);
    expect(result.activeToday, 1);
    expect(result.newByDay.last.count, 1);
  });

  test('returned means opened again on a later day', () {
    final result = stats([
      installRecord('once', firstSeen: daysAgo(3)),
      installRecord(
        'same-day',
        firstSeen: daysAgo(3, hour: 2),
        lastSeen: daysAgo(3, hour: 9),
      ),
      installRecord('back', firstSeen: daysAgo(3), lastSeen: daysAgo(1)),
      installRecord('loyal', firstSeen: daysAgo(40), lastSeen: daysAgo(0)),
    ]);

    expect(result.returned, 2);
    expect(result.returnedPercent, 50);
  });

  test('versions and languages cover active installs, largest first', () {
    final result = stats([
      installRecord('a', firstSeen: daysAgo(1), lang: 'en'),
      installRecord('b', firstSeen: daysAgo(2), lang: 'hi'),
      installRecord('c', firstSeen: daysAgo(3), lang: 'en'),
      installRecord(
        'd',
        firstSeen: daysAgo(4),
        version: '1.4.0',
        build: 9,
        lang: '',
      ),
      // Not seen for 30 days: left out of the splits.
      installRecord(
        'e',
        firstSeen: daysAgo(80),
        lastSeen: daysAgo(45),
        version: '1.3.1',
        build: 7,
        lang: 'ta',
      ),
    ]);

    expect(result.versions, const [
      StatSlice('1.4.1 (10)', 3),
      StatSlice('1.4.0 (9)', 1),
    ]);
    expect(result.languages, const [
      StatSlice('en', 2),
      StatSlice('hi', 1),
      StatSlice('unknown', 1),
    ]);
  });

  test('equal slices are ordered by name', () {
    final result = stats([
      installRecord('a', firstSeen: daysAgo(1), lang: 'te'),
      installRecord('b', firstSeen: daysAgo(1), lang: 'hi'),
    ]);

    expect(result.languages.map((slice) => slice.label), ['hi', 'te']);
  });

  test('new installs per day, oldest first', () {
    final result = stats([
      installRecord('a', firstSeen: daysAgo(0)),
      installRecord('b', firstSeen: daysAgo(0)),
      installRecord('c', firstSeen: daysAgo(13)),
      installRecord('d', firstSeen: daysAgo(14)),
    ]);

    expect(result.newByDay.first.count, 1);
    expect(result.newByDay.last.count, 2);
    expect(result.newByDay.fold(0, (sum, day) => sum + day.count), 3);
  });

  test('activeBelow counts the installs a forced update would stop', () {
    final result = stats([
      installRecord('a', firstSeen: daysAgo(1), build: 10),
      installRecord('b', firstSeen: daysAgo(1), build: 9),
      installRecord('c', firstSeen: daysAgo(1), build: 7),
      installRecord(
        'gone',
        firstSeen: daysAgo(90),
        lastSeen: daysAgo(60),
        build: 3,
      ),
    ]);

    expect(result.activeBelow(10), 2);
    expect(result.activeBelow(9), 1);
    expect(result.activeBelow(0), 0);
    expect(result.activeBelow(99), 3);
  });

  test('labels and percentages', () {
    expect(AdminStats.versionLabel('1.4.1', 10), '1.4.1 (10)');
    expect(AdminStats.versionLabel('1.4.1', 0), '1.4.1');
    expect(AdminStats.versionLabel('', 10), 'build 10');
    expect(AdminStats.versionLabel('', 0), 'unknown');
    expect(AdminStats.percent(1, 3), 33);
    expect(AdminStats.percent(2, 3), 67);
    expect(AdminStats.percent(5, 0), 0);
  });
}
