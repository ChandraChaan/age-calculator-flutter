import 'package:agecalculator/models/app_info.dart';
import 'package:agecalculator/models/feedback.dart';
import 'package:agecalculator/models/remote_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RemoteSettings', () {
    test('a full document is read', () {
      final settings = RemoteSettings.fromMap(const {
        'minBuild': 8,
        'latestBuild': 10,
        'notice': {
          'id': 'n1',
          'title': 'Hello',
          'body': 'Widgets are new',
          'link': 'https://chandrachaan.com/',
        },
      });

      expect(settings.minBuild, 8);
      expect(settings.latestBuild, 10);
      expect(
        settings.notice,
        const Notice(
          id: 'n1',
          title: 'Hello',
          body: 'Widgets are new',
          link: 'https://chandrachaan.com/',
        ),
      );
    });

    test('anything malformed falls back to no update, never a lock', () {
      for (final map in <Map<Object?, Object?>>[
        const {},
        const {'minBuild': '99', 'latestBuild': 10.5},
        const {'minBuild': -4, 'latestBuild': null},
        const {'minBuild': true},
      ]) {
        final settings = RemoteSettings.fromMap(map);
        expect(settings.minBuild, 0, reason: '$map');
        expect(settings.updateFor(10), isNot(UpdateState.required));
      }
    });

    test('the newest build is never older than the oldest allowed', () {
      final settings = RemoteSettings.fromMap(const {
        'minBuild': 9,
        'latestBuild': 3,
      });

      expect(settings.latestBuild, 9);
    });

    test('what a build should do', () {
      const settings = RemoteSettings(minBuild: 8, latestBuild: 10);

      expect(settings.updateFor(7), UpdateState.required);
      expect(settings.updateFor(8), UpdateState.available);
      expect(settings.updateFor(9), UpdateState.available);
      expect(settings.updateFor(10), UpdateState.none);
      expect(settings.updateFor(11), UpdateState.none);
      // An unknown build is never told to update.
      expect(settings.updateFor(0), UpdateState.none);
      expect(RemoteSettings.none.updateFor(1), UpdateState.none);
    });

    test('a bad announcement is dropped, the rest is kept', () {
      for (final notice in <Object?>[
        'hello',
        const {'title': 'No id'},
        const {'id': '', 'title': 'Empty id'},
        const {'id': 'n', 'title': '   '},
        {'id': 'n', 'title': 'x' * 81},
        {'id': 'n', 'title': 'ok', 'body': 'x' * 501},
        const {'id': 'n', 'title': 'ok', 'body': 7},
      ]) {
        final settings = RemoteSettings.fromMap({
          'minBuild': 2,
          'latestBuild': 3,
          'notice': notice,
        });
        expect(settings.notice, isNull, reason: '$notice');
        expect(settings.minBuild, 2);
      }
    });

    test('only https links are kept', () {
      Notice? parse(Object? link) =>
          Notice.tryParse({'id': 'n', 'title': 'ok', 'link': link});

      expect(parse('https://example.com/a')!.link, 'https://example.com/a');
      for (final bad in <Object?>[
        'http://example.com',
        'intent://evil',
        'javascript:alert(1)',
        'https://',
        'example.com',
        42,
        'https://example.com/${'a' * 300}',
      ]) {
        final notice = parse(bad);
        expect(notice, isNotNull);
        expect(notice!.link, isNull, reason: '$bad');
      }
    });

    test('survives being kept on the phone', () {
      const settings = RemoteSettings(
        minBuild: 8,
        latestBuild: 10,
        notice: Notice(id: 'n1', title: 'Hello', link: 'https://a.example/'),
      );

      expect(RemoteSettings.decode(settings.encode()), settings);
      expect(
        RemoteSettings.decode(RemoteSettings.none.encode()),
        RemoteSettings.none,
      );
    });

    test('an unreadable cache is no settings', () {
      expect(RemoteSettings.decode(null), RemoteSettings.none);
      expect(RemoteSettings.decode(''), RemoteSettings.none);
      expect(RemoteSettings.decode('{not json'), RemoteSettings.none);
      expect(RemoteSettings.decode('[1, 2]'), RemoteSettings.none);
    });

    test('the stored shape is what the security rules accept', () {
      expect(const RemoteSettings().toMap(), {'minBuild': 0, 'latestBuild': 0});
      expect(
        const RemoteSettings(
          latestBuild: 10,
          notice: Notice(id: 'n1', title: 'Hello'),
        ).toMap(),
        {
          'minBuild': 0,
          'latestBuild': 10,
          'notice': {'id': 'n1', 'title': 'Hello', 'body': ''},
        },
      );
    });
  });

  group('AppInfo', () {
    test('reads what the platform reports', () {
      final info = AppInfo.parse(version: '1.4.1', build: '10');

      expect(info, const AppInfo(version: '1.4.1', build: 10));
      expect(info.label, 'Version 1.4.1 (10)');
      expect(info.isKnown, isTrue);
    });

    test('a malformed build number is unknown, not a crash', () {
      expect(AppInfo.parse(version: '1.4.1', build: '').build, 0);
      expect(AppInfo.parse(version: '1.4.1', build: 'abc').build, 0);
      expect(AppInfo.parse(version: '1.4.1', build: '-3').build, 0);
      expect(AppInfo.parse(version: '1.4.1', build: '').label, 'Version 1.4.1');
      expect(AppInfo.unknown.label, 'Version unknown');
      expect(AppInfo.unknown.isKnown, isFalse);
    });
  });

  group('FeedbackDraft', () {
    test('needs some text, and not too much', () {
      FeedbackDraft draft(String text) =>
          FeedbackDraft(kind: FeedbackKind.idea, text: text);

      expect(draft('').isValid, isFalse);
      expect(draft('   \n ').isValid, isFalse);
      expect(draft('  hello  ').isValid, isTrue);
      expect(draft('  hello  ').cleanText, 'hello');
      expect(draft('x' * FeedbackDraft.maxLength).isValid, isTrue);
      expect(draft('x' * (FeedbackDraft.maxLength + 1)).isValid, isFalse);
    });

    test('an unknown kind reads as an idea', () {
      expect(FeedbackKind.parse('problem'), FeedbackKind.problem);
      expect(FeedbackKind.parse('praise'), FeedbackKind.praise);
      expect(FeedbackKind.parse('rant'), FeedbackKind.idea);
      expect(FeedbackKind.parse(null), FeedbackKind.idea);
    });
  });
}
