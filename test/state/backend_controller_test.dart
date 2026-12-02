import 'package:agecalculator/models/app_info.dart';
import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/install_record.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:agecalculator/services/app_backend.dart';
import 'package:agecalculator/state/backend_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_backend.dart';

const _info = AppInfo(version: '1.4.1', build: 10);
const _report = InstallReport(version: '1.4.1', build: 10, lang: 'en');

void main() {
  late FakeAppBackend backend;
  late DateTime now;

  setUp(() {
    backend = FakeAppBackend();
    now = DateTime.utc(2026, 6, 15, 12);
  });

  Future<BackendController> controller({
    Map<String, Object> stored = const {},
    AppInfo info = _info,
    String language = 'en',
    bool statsDefaultOn = false,
  }) async {
    SharedPreferences.setMockInitialValues(stored);
    final controller = BackendController(
      backend: backend,
      prefs: await SharedPreferences.getInstance(),
      info: info,
      language: () => language,
      clock: () => now,
      statsDefaultOn: statsDefaultOn,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  /// A second launch on the same phone: same stored preferences.
  Future<BackendController> relaunch({bool statsDefaultOn = false}) async {
    final controller = BackendController(
      backend: backend,
      prefs: await SharedPreferences.getInstance(),
      info: _info,
      language: () => 'en',
      clock: () => now,
      statsDefaultOn: statsDefaultOn,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  group('statistics', () {
    test('nothing is reported until the user says yes', () async {
      final app = await controller();

      await app.start();

      expect(app.askStats, isTrue);
      expect(app.sharing, isFalse);
      expect(backend.reports, isEmpty);
    });

    test('saying yes reports straight away, with only version, build and '
        'language', () async {
      final app = await controller(language: 'HI');
      await app.start();

      await app.setShareStats(true);

      expect(app.askStats, isFalse);
      expect(app.sharing, isTrue);
      expect(backend.reports, [
        const InstallReport(version: '1.4.1', build: 10, lang: 'hi'),
      ]);
    });

    test('saying no reports nothing, now or on later launches', () async {
      final app = await controller();
      await app.start();
      await app.setShareStats(false);

      now = now.add(const Duration(days: 3));
      final later = await relaunch();
      await later.start();

      expect(later.askStats, isFalse);
      expect(later.sharing, isFalse);
      expect(backend.reports, isEmpty);
    });

    test('at most one report per day', () async {
      final app = await controller();
      await app.setShareStats(true);
      expect(backend.reports, hasLength(1));

      now = now.add(const Duration(hours: 6));
      await (await relaunch()).start();
      expect(backend.reports, hasLength(1));

      now = now.add(const Duration(days: 1));
      await (await relaunch()).start();
      expect(backend.reports, [_report, _report]);
    });

    test('a failed report is tried again on the next launch', () async {
      final app = await controller();
      backend.failure = const BackendOffline();
      await app.setShareStats(true);
      expect(backend.reports, isEmpty);

      backend.failure = null;
      await (await relaunch()).start();

      expect(backend.reports, [_report]);
    });

    test('turning sharing off stops the reports', () async {
      final app = await controller();
      await app.setShareStats(true);
      await app.setShareStats(false);

      now = now.add(const Duration(days: 2));
      await (await relaunch()).start();

      expect(backend.reports, hasLength(1));
    });

    test('an unknown version is never reported', () async {
      final app = await controller(info: AppInfo.unknown);

      await app.setShareStats(true);

      expect(backend.reports, isEmpty);
    });

    test('a long language tag is cut to what the rules accept', () async {
      final app = await controller(language: 'zh-Hant-TW-x');

      await app.setShareStats(true);

      expect(backend.reports.single.lang, 'zh-hant-');
      expect(backend.reports.single.lang.length, lessThanOrEqualTo(8));
    });

    test('a build that counts by default reports without being asked, and '
        'still honours no', () async {
      final app = await controller(statsDefaultOn: true);
      await app.start();

      expect(app.askStats, isFalse);
      expect(app.sharing, isTrue);
      expect(backend.reports, hasLength(1));

      await app.setShareStats(false);
      now = now.add(const Duration(days: 1));
      await (await relaunch(statsDefaultOn: true)).start();

      expect(backend.reports, hasLength(1));
    });

    test('deleting removes what was sent and turns sharing off', () async {
      final app = await controller();
      await app.setShareStats(true);

      await app.deleteMyData();

      expect(backend.deletions, 1);
      expect(app.sharing, isFalse);
      now = now.add(const Duration(days: 1));
      await (await relaunch()).start();
      expect(backend.reports, hasLength(1));
    });

    test('sharing is off even when the deletion could not reach the '
        'backend', () async {
      final app = await controller();
      await app.setShareStats(true);
      backend.failure = const BackendOffline();

      await expectLater(app.deleteMyData(), throwsA(isA<BackendOffline>()));

      expect(app.sharing, isFalse);
      expect(backend.deletions, 0);
    });
  });

  group('remote settings', () {
    test('are fetched once per launch and kept for the next one', () async {
      backend.settings = const RemoteSettings(minBuild: 0, latestBuild: 12);
      final app = await controller();
      var changes = 0;
      app.addListener(() => changes++);

      await app.start();
      await app.start();

      expect(backend.settingsFetches, 1);
      expect(app.update, UpdateState.available);
      expect(changes, 1);

      backend.failure = const BackendOffline();
      final offline = await relaunch();
      expect(offline.update, UpdateState.available);
      await offline.start();
      expect(offline.update, UpdateState.available);
    });

    test('a forced update holds without a connection, and lifts when the '
        'owner lifts it', () async {
      backend.settings = const RemoteSettings(minBuild: 11, latestBuild: 11);
      await (await controller()).start();

      backend.failure = const BackendOffline();
      final offline = await relaunch();
      await offline.start();
      expect(offline.update, UpdateState.required);

      backend
        ..failure = null
        ..settings = const RemoteSettings(latestBuild: 11);
      expect(await offline.refreshSettings(), isTrue);
      expect(offline.update, UpdateState.available);
    });

    test('no settings, no update', () async {
      final app = await controller();

      await app.start();

      expect(app.update, UpdateState.none);
      expect(app.notice, isNull);
    });

    test('an unknown build is never asked to update', () async {
      backend.settings = const RemoteSettings(minBuild: 99, latestBuild: 99);
      final app = await controller(info: AppInfo.unknown);

      await app.start();

      expect(app.update, UpdateState.none);
    });

    test('a closed announcement stays closed; a new one shows', () async {
      const first = Notice(id: 'n1', title: 'Hello');
      backend.settings = const RemoteSettings(notice: first);
      final app = await controller();
      await app.start();
      expect(app.notice, first);

      await app.dismissNotice();
      expect(app.notice, isNull);

      final again = await relaunch();
      await again.start();
      expect(again.notice, isNull);

      const second = Notice(id: 'n2', title: 'Hello again');
      backend.settings = const RemoteSettings(notice: second);
      await again.refreshSettings();
      expect(again.notice, second);
    });

    test(
      'the settings are read whether or not statistics are shared',
      () async {
        backend.settings = const RemoteSettings(latestBuild: 12);
        final app = await controller();
        await app.setShareStats(false);

        await app.start();

        expect(app.update, UpdateState.available);
        expect(backend.reports, isEmpty);
      },
    );
  });

  group('an app left open', () {
    test('is counted again on the next day it is used', () async {
      final app = await controller();
      await app.setShareStats(true);
      await app.start();
      expect(backend.reports, hasLength(1));

      now = now.add(const Duration(hours: 2));
      await app.resume();
      expect(backend.reports, hasLength(1));

      now = now.add(const Duration(days: 1));
      await app.resume();
      expect(backend.reports, hasLength(2));
    });

    test(
      'learns of a required update, without asking on every return',
      () async {
        final app = await controller();
        await app.start();
        expect(backend.settingsFetches, 1);

        backend.settings = const RemoteSettings(minBuild: 11, latestBuild: 11);
        now = now.add(const Duration(minutes: 30));
        await app.resume();
        expect(backend.settingsFetches, 1);
        expect(app.update, UpdateState.none);

        now = now.add(BackendController.settingsMaxAge);
        await app.resume();
        expect(backend.settingsFetches, 2);
        expect(app.update, UpdateState.required);
      },
    );

    test('returning before the app has started does nothing', () async {
      final app = await controller();

      await app.resume();

      expect(backend.settingsFetches, 0);
    });

    test('never reports for someone who said no', () async {
      final app = await controller();
      await app.setShareStats(false);
      await app.start();

      now = now.add(const Duration(days: 2));
      await app.resume();

      expect(backend.reports, isEmpty);
    });
  });

  group('feedback', () {
    test('is sent with the version and language, and nothing else', () async {
      final app = await controller();
      const draft = FeedbackDraft(kind: FeedbackKind.problem, text: ' Hi ');

      await app.sendFeedback(draft);

      expect(backend.feedback.single.$1, same(draft));
      expect(backend.feedback.single.$2, _report);
    });

    test('a failure reaches the caller', () async {
      final app = await controller();
      backend.failure = const BackendOffline();

      await expectLater(
        app.sendFeedback(
          const FeedbackDraft(kind: FeedbackKind.idea, text: 'Hi'),
        ),
        throwsA(isA<BackendOffline>()),
      );
    });
  });
}
